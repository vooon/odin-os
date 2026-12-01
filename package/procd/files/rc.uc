// SPDX-License-Identifier: Apache-2.0
//
// Start-up script support for Odin OS. A script in /etc/init.d is a ucode
// program that describes one service and hands it to run():
//
//   #!/usr/bin/ucode
//   // rc: start=50 stop=50
//   import { run, daemon } from 'odin.rc';
//   run({
//       name: 'example',
//       setup: () => { ... },            // optional, before the instances start
//       instances: () => ({ main: daemon([ '/usr/sbin/exampled', '-f' ]) }),
//       started: () => { ... },          // optional, after procd took the instances
//       stop: () => { ... },             // optional, after the instances stopped
//       shutdown: () => { ... },         // optional, when the system goes down
//   });
//
// procd runs the links in /etc/rc.d (made at build time from the "rc:"
// line) with "boot" at start-up and "shutdown" on the way down. The
// instances are registered with procd over ubus; procd starts them, sends
// their output to the log and restarts them if they die.

import * as ubus from 'ubus';

let conn;

function bus() {
	conn ??= ubus.connect();
	if (!conn) {
		warn(`rc: cannot reach ubus: ${ubus.error()}\n`);
		exit(1);
	}
	return conn;
}

// One supervised process. Options are procd's instance fields (env, nice,
// user, pidfile, term_timeout, ...); respawn: false turns restarting off.
export function daemon(command, options) {
	let inst = {
		command,
		stdout: true,
		stderr: true,
		// Give up after 5 restarts unless the process stayed up for an
		// hour; wait 5 s between attempts.
		respawn: [ '3600', '5', '5' ],
		...(options ?? {}),
	};
	if (inst.respawn === false)
		delete inst.respawn;
	return inst;
};

function start(def) {
	if (def.setup && def.setup() === false)
		return 1;
	if (!def.instances)
		return 0;
	let instances = def.instances();
	if (!instances)
		return 0;
	bus().call('service', 'set', { name: def.name, script: SCRIPT_NAME, instances });
	if (bus().error())
		return 1;
	if (def.started && def.started() === false)
		return 1;
	return 0;
}

function stop(def) {
	if (def.instances)
		bus().call('service', 'delete', { name: def.name });
	def.stop?.();
	return 0;
}

export function run(def) {
	let action = ARGV[0] ?? 'help';
	let rc = 0;

	switch (action) {
	case 'boot':
	case 'start':
		rc = start(def);
		break;
	case 'stop':
		rc = stop(def);
		break;
	case 'restart':
		stop(def);
		rc = start(def);
		break;
	case 'shutdown':
		// procd stops the instances itself when it goes down.
		def.shutdown?.();
		break;
	case 'running':
		// procd calls this once it has taken the service over.
		break;
	case 'status':
		printf('%.J\n', bus().call('service', 'list', { name: def.name, verbose: true }));
		break;
	default:
		warn(`Usage: ${SCRIPT_NAME} boot|start|stop|restart|shutdown|status\n`);
		rc = 1;
	}
	exit(rc);
};
