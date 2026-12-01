// SPDX-License-Identifier: Apache-2.0
//
// odin-agent: the device's web page. Shows slot status, takes a firmware
// upload and streams it into SWUpdate, reboots on request. Updates and
// reboots are refused while the real-time core reports "armed".

#include <httplib.h>

#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <mutex>
#include <sstream>
#include <string>
#include <thread>

#include <fcntl.h>
#include <sys/stat.h>
#include <sys/sysinfo.h>
#include <time.h>
#include <sys/wait.h>
#include <unistd.h>

extern "C" {
#include <network_ipc.h>
}

#include "page.h"

namespace {

enum class Core { disarmed, armed, absent };

// The state comes from the real-time core itself, through a command that
// does not depend on the flight controller process.
Core core_state()
{
	int rc = std::system("/usr/bin/odin-core-status -q");
	if (rc == -1 || !WIFEXITED(rc))
		return Core::absent;
	switch (WEXITSTATUS(rc)) {
	case 0: return Core::disarmed;
	case 1: return Core::armed;
	default: return Core::absent;
	}
}

const char *core_name(Core c)
{
	switch (c) {
	case Core::disarmed: return "disarmed";
	case Core::armed: return "armed";
	default: return "absent";
	}
}

std::string run(const char *cmd)
{
	std::string out;
	if (FILE *f = popen(cmd, "r")) {
		char buf[256];
		while (size_t n = fread(buf, 1, sizeof buf, f))
			out.append(buf, n);
		pclose(f);
	}
	while (!out.empty() && (out.back() == '\n' || out.back() == ' '))
		out.pop_back();
	return out;
}

std::string read_file(const char *path)
{
	std::ifstream f(path);
	std::stringstream ss;
	ss << f.rdbuf();
	return ss.str();
}

std::string json_str(const std::string &s)
{
	std::string o = "\"";
	for (unsigned char c : s) {
		if (c == '"' || c == '\\') {
			o += '\\';
			o += static_cast<char>(c);
		} else if (c < 0x20) {
			char b[8];
			snprintf(b, sizeof b, "\\u%04x", c);
			o += b;
		} else {
			o += static_cast<char>(c);
		}
	}
	return o + "\"";
}

std::string running_slot()
{
	std::string cmdline = read_file("/proc/cmdline");
	auto p = cmdline.find("rauc.slot=");
	return p == std::string::npos ? "" : cmdline.substr(p + 10, 1);
}

std::string os_version()
{
	std::ifstream f("/etc/os-release");
	for (std::string line; std::getline(f, line);)
		if (line.rfind("VERSION_ID=", 0) == 0)
			return line.substr(11);
	return "";
}

std::string status_json()
{
	struct sysinfo si {};
	sysinfo(&si);
	std::ostringstream o;
	o << "{\"version\":" << json_str(os_version())
	  << ",\"slot\":" << json_str(running_slot())
	  << ",\"boot_order\":" << json_str(run("fw_printenv -n BOOT_ORDER 2>/dev/null"))
	  << ",\"attempts_a\":" << json_str(run("fw_printenv -n BOOT_A_LEFT 2>/dev/null"))
	  << ",\"attempts_b\":" << json_str(run("fw_printenv -n BOOT_B_LEFT 2>/dev/null"))
	  << ",\"core\":\"" << core_name(core_state()) << "\""
	  << ",\"time\":" << static_cast<long long>(time(nullptr))
	  << ",\"uptime\":" << si.uptime
	  << ",\"mem_total_kb\":" << si.totalram * si.mem_unit / 1024
	  << ",\"mem_free_kb\":" << si.freeram * si.mem_unit / 1024 << "}";
	return o.str();
}

void reply(httplib::Response &res, int code, bool ok, const std::string &msg)
{
	res.status = code;
	res.set_content(std::string("{\"ok\":") + (ok ? "true" : "false") +
				",\"message\":" + json_str(msg) + "}",
			"application/json");
}

std::string last_error;

int collect_status(ipc_message *msg)
{
	if (msg->data.status.current == FAILURE && msg->data.status.desc[0])
		last_error = msg->data.status.desc;
	return 0;
}

// The board has no real-time clock. The time of the last run is kept as the
// modification time of this file and restored at boot by /etc/init.d/S00time.
const char *const time_stamp = "/data/var/lib/last-time";

void save_time()
{
	int fd = open(time_stamp, O_WRONLY | O_CREAT | O_CLOEXEC, 0644);
	if (fd < 0)
		return;
	futimens(fd, nullptr);
	close(fd);
}

std::mutex update_lock;
std::atomic<bool> reboot_pending{false};

void reboot_later()
{
	if (reboot_pending.exchange(true))
		return;
	std::thread([] {
		sleep(2); // let the HTTP answer reach the client
		std::system("/sbin/reboot");
	}).detach();
}

} // namespace

int main()
{
	httplib::Server svr;
	// One client at a time is the normal case; keep the pool small.
	svr.new_task_queue = [] { return new httplib::ThreadPool(2); };

	svr.Get("/", [](const httplib::Request &, httplib::Response &res) {
		res.set_content(page_html, "text/html; charset=utf-8");
	});

	svr.Get("/api/status", [](const httplib::Request &, httplib::Response &res) {
		res.set_content(status_json(), "application/json");
	});

	// The body is the raw .swu file; it is streamed, never held in memory.
	svr.Post("/api/update", [](const httplib::Request &, httplib::Response &res,
				   const httplib::ContentReader &body) {
		if (core_state() == Core::armed)
			return reply(res, 409, false, "refused: the flight controller is armed");
		std::unique_lock<std::mutex> lk(update_lock, std::try_to_lock);
		if (!lk.owns_lock())
			return reply(res, 409, false, "an update is already running");

		struct swupdate_request req;
		swupdate_prepare_req(&req);
		req.source = SOURCE_WEBSERVER;
		int fd = ipc_inst_start_ext(&req, sizeof req);
		if (fd < 0)
			return reply(res, 503, false, "the updater does not answer");

		last_error.clear();
		bool sent = body([&](const char *data, size_t len) {
			return ipc_send_data(fd, const_cast<char *>(data), static_cast<int>(len)) >= 0;
		});
		ipc_end(fd);
		int result = ipc_wait_for_complete(collect_status);

		if (!sent || result != SUCCESS)
			return reply(res, 422, false,
				     last_error.empty() ? "the update was rejected" : last_error);
		reply(res, 200, true, "installed; reboot to start the new version");
	});

	// The page sends the browser's time (seconds since 1970) when it opens.
	svr.Post("/api/time", [](const httplib::Request &req, httplib::Response &res) {
		if (core_state() == Core::armed)
			return reply(res, 409, false, "refused: the flight controller is armed");
		char *end = nullptr;
		long long t = strtoll(req.body.c_str(), &end, 10);
		if (end == req.body.c_str() || t < 1735689600LL) // before 2025: not a real clock
			return reply(res, 400, false, "not a usable time");
		long long diff = t - static_cast<long long>(time(nullptr));
		if (diff > -2 && diff < 2)
			return reply(res, 200, true, "clock already set");
		struct timespec ts {};
		ts.tv_sec = static_cast<time_t>(t);
		if (clock_settime(CLOCK_REALTIME, &ts) != 0)
			return reply(res, 500, false, "could not set the clock");
		save_time();
		reply(res, 200, true, "clock set");
	});

	svr.Post("/api/reboot", [](const httplib::Request &, httplib::Response &res) {
		if (core_state() == Core::armed)
			return reply(res, 409, false, "refused: the flight controller is armed");
		reboot_later();
		reply(res, 200, true, "rebooting");
	});

	std::thread([] {
		for (;;) {
			sleep(300);
			save_time();
		}
	}).detach();

	if (!svr.listen("0.0.0.0", 80)) {
		perror("odin-agent: listen on port 80");
		return 1;
	}
	return 0;
}
