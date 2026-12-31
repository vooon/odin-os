# Init and services

How Odin OS starts, what runs as process 1, and how to write a service.

Init is OpenWrt's **procd**, with **ubus** as the message bus and **logd**
for the log. OpenWrt's shell layer (`rc.common`, `jshn`, UCI) is not used:
a start-up script is a small **ucode** program.

## From the kernel to the services

| Step | Program | What it does |
| --- | --- | --- |
| 1 | `/sbin/init` | The first program the kernel runs. Part of procd. Mounts `/proc`, `/sys`, `/dev` and `/tmp`, opens the console, loads the modules listed in `/etc/modules-boot.d`, runs `/etc/preinit`, then replaces itself with procd |
| 2 | `/etc/preinit` | Empty here. OpenWrt mounts its root overlay at this point; our root is read-only and needs nothing |
| 3 | `/sbin/procd` | Process 1 from here on. Goes through its states: *early* (fills `/dev` from kernel events, rules in `/etc/hotplug.json`), *ubus* (starts `/sbin/ubusd`), *init* (reads `/etc/inittab`) |
| 4 | `/etc/rc.d/S*` | The start-up scripts, in order of their number, each called with `boot` |

On the way down procd runs `/etc/rc.d/K*` with `shutdown`, stops the
services, and restarts or powers off.

The boot log on the serial console shows the states as `- preinit -`,
`- early -`, `- ubus -`, `- init -`.

### `/etc/inittab`

```
::sysinit:/etc/init.d/rcS S boot
::shutdown:/etc/init.d/rcS K shutdown
::askconsole:/bin/login
```

The first two lines look like they run a script `/etc/init.d/rcS`. They do
not, and no such file exists: for `sysinit` and `shutdown` procd ignores
the path and takes only the two words after it, running `/etc/rc.d/<first>*`
with `<second>` as the argument. The form is kept because it is the one
procd's parser expects. The third line puts a login on the console after
Enter is pressed.

### What is not there

- `/sbin/upgraded`: what procd turns into during an OpenWrt `sysupgrade`.
  Updates here are A/B slots written by SWUpdate, so it is not installed.
- BusyBox `init`, `syslogd`, `klogd` and `logread`: replaced by procd and
  by `logd` and `logread` from ubox.

## A service

A script in `/etc/init.d` describes one service and hands it to the
`odin.rc` module (`/usr/share/ucode/odin/rc.uc`), which registers it with
procd over ubus:

```
#!/usr/bin/ucode
// rc: start=50 stop=50
import { run, daemon } from 'odin.rc';

run({
	name: 'dropbear',
	instances: () => ({
		main: daemon([ '/usr/sbin/dropbear', '-F', '-R', '-s', '-D', '/etc/dropbear', '-p', '22' ]),
	}),
});
```

procd starts each instance, sends its output to the log and restarts it
when it dies. The program must stay in the foreground.

### The `// rc:` line

`start=NN` and `stop=NN` give the place in the start and stop order. The
root filesystem is read-only, so the links `/etc/rc.d/SNNname` and
`/etc/rc.d/KNNname` are made from this line when the image is built
(`board/common/post-build.sh`). A script without a `stop` number is not
called on the way down.

### `run()` fields

| Field | When it is called |
| --- | --- |
| `name` | Name of the service in procd |
| `setup` | Before the instances start. Returning `false` stops the start with an error |
| `instances` | Returns the processes to supervise, by name. Leave it out for a script that only does something once |
| `started` | After procd has taken the instances, for work that needs them running |
| `stop` | After the instances were stopped by hand |
| `shutdown` | When the system goes down |

### `daemon(command, options)`

`command` is the argument list. Defaults: output and errors go to the log,
and the process is restarted after 5 s, at most 5 times unless it stayed up
for an hour. `options` are procd's instance fields (`env`, `nice`, `user`,
`pidfile`, `term_timeout`, ...) and override the defaults; `respawn: false`
turns restarting off.

### Scripts in the image

| Order | Script | What it is |
| --- | --- | --- |
| 10 | `boot` | Host name, loopback, sysctl, the data partition (grown on first boot, mounted, directories), clock, random seed |
| 12 | `log` | `logd` |
| 15 | `param` | `odin-paramd`, the parameter store: definitions from `/usr/share/odin/params.d`, values in `/data/etc/odin/params.json`, ubus object `odin.param`. Only on `milkv_duo_256m_a53` |
| 40 | `usbgadget` | USB network and MTP |
| 41 | `dhcp` | DHCP server for the USB network |
| 45 | `usbmode` | `odin-usbmode`: the USB port as device or host; stops and starts `usbgadget` and `dhcp` with the role. Ends with a warning where the kernel has no role switch |
| 50 | `dropbear` | SSH on every network, logins by key only; the keys are `/data/etc/dropbear/authorized_keys` |
| 60 | `wpad` | hostapd and wpa_supplicant, two instances of one program, idle until the manager gives them an interface. Only on `milkv_duo_256m_a53` |
| 62 | `wifi` | `odin-wifi`, the Wi-Fi manager: follows the `WIFI_*` parameters, drives wpad, runs the DHCP server or client. Only on `milkv_duo_256m_a53` |
| 80 | `swupdate` | The updater |
| 81 | `odin-agent` | Web page and API |
| 99 | `slotgood` | Marks the running slot good if the system is healthy |

## Using it

```sh
service                           # every service: start order, state, processes
service dropbear                  # one of them; exit status 0 if it runs
service dropbear restart          # also: start, stop
ubus call service list            # all procd knows, as JSON
logread                           # the log; logread -f follows it
```

The states are `running`, `stopped`, `failed` (its processes ended and are
not restarted), `partly` (some of them), and `once` for a script that has
no processes. `service` calls the script in `/etc/init.d` for an action.
There is no `enable` or `disable`: the root filesystem is read-only and the
start order is fixed when the image is built.

To add a service, put a script into the root overlay
(`board/common/rootfs-overlay/etc/init.d/`), or install it from a package,
with a `// rc:` line and the executable bit set. A service that has
parameters installs their definitions from its package with
`$(call odin-param-definitions,<yaml>,<name>)` and calls `param.wait()`
before it reads them (`docs/design.md`, "Parameters").
