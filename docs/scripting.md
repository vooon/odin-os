# Scripting

Which language to use for the glue around the compiled programs: start-up
scripts, small tools, one-off helpers.

## Rule

- **ucode** for anything with logic: decisions, data, parsing, talking to
  ubus.
- **Shell** only for a wrapper that prepares the environment and then
  replaces itself with the real program (`exec`).
- **C++** for daemons that are time-critical or handle data. A daemon
  that only supervises (waits for events, then starts, stops or
  configures other programs) may be ucode: `odin-usbmode` and `odin-wifi`
  are.

No other interpreter is in the image: no Python, Lua or Perl.

## Why ucode

ucode is OpenWrt's small script language, with JavaScript-like syntax. We
already depend on it: procd's start-up scripts here are ucode programs
(see [init.md](init.md)).

- **Real data types.** Arrays, objects and JSON are part of the language.
  Shell has only strings, and every list or key-value structure in it is
  a quoting risk.
- **Commands are arrays.** `system([ 'mount', '/data' ])` runs the program
  with exactly those arguments. No word splitting, no globbing, no
  quoting rules to get wrong.
- **Errors are visible.** A failed call returns a value the script can
  test, and exceptions can be caught. A shell script carries on past
  failures unless every line is guarded.
- **It talks to the system directly.** The `ubus` module calls procd and
  other services without spawning helper programs; `fs` reads and writes
  files; `uloop` gives timers and events.
- **Small.** The interpreter and its library are about 210 kB, and a
  script starts in a few milliseconds.
- **Modules.** Shared code is imported, not sourced: start-up scripts
  share `odin.rc` (`/usr/share/ucode/odin/rc.uc`).

Modules in the image: `fs`, `io`, `log`, `math`, `socket`, `struct`,
`ubus`, `udebug`, `uloop`; where the image has Wi-Fi also `nl80211` and
`rtnl`. Our own: `odin.rc`, and with the parameter store `odin.param` and
the generated constants `odin.params.<name>`.

### Where modules are found

`import` looks in these places, in this order:

1. `/usr/lib/ucode/` (compiled modules) and `/usr/share/ucode/` (script
   modules), both in the read-only image;
2. `/data/opt/share/ucode/`, for script modules added on a running
   board;
3. the current directory.

`import { hi } from 'demo.hello'` loads `demo/hello.uc` from the first
place that has it. The image comes first on purpose: a file on the data
partition can add a module but cannot replace one the start-up scripts
use. Tested on the Milk-V Duo, including an attempt to shadow `odin.rc`.

## Where shell stays

ucode cannot replace its own process with another program: it has
`system()` and `fs.popen()`, which start a child, but no `exec`. So a
wrapper that should leave only the real program running is a shell
script. `isp-tool` is the example: it prepares a work directory, sets
environment variables and ends with `exec isp_tool_daemon`, so signals and
the exit code belong to the daemon itself.

Keep such a wrapper short and without logic. When it grows conditions or
loops, move them to ucode and let the service definition start the
program: under procd a start-up script does not need `exec` at all,
because procd starts the daemon from the argument list the script gives
it.

BusyBox `sh` is also what you get on the console and over SSH. That is
interactive use and not covered by this rule.

## Conventions

- First line `#!/usr/bin/ucode`, then an SPDX licence line.
- Scripts in the image go to `/etc/init.d` (services), `/usr/sbin`
  (daemons) or `/usr/bin`,
  shared modules to `/usr/share/ucode/odin/`.
- The root filesystem is read-only. Scripts added on a running board for
  development live on the data partition, their modules in
  `/data/opt/share/ucode/`.
- Pass commands as arrays. A command given as one string goes through
  the shell, and that is allowed only when the shell is what you need:
  - file name patterns, as in
    `system('sysctl -q -p /etc/sysctl.d/*.conf')`;
  - redirection, as in ``fs.popen(`fw_printenv -n ${name} 2>/dev/null`)``
    (`fs.popen()` takes only a string).

  The string must then be fixed text, or contain only values the script
  itself defines. Never put outside input into it (a file's contents, a
  request parameter, a name read from the card): build an array for that,
  or list the files with `fs.glob()` and pass them as arguments.
