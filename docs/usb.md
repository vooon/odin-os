# The USB port: gadget or Wi-Fi

The SoC has one USB 2.0 controller, and at any moment it is either a
device or a host. The board needs both: a connector that makes it a
device for a computer (network, files, updates), and a USB Wi-Fi module,
which needs a host. So the port has two modes and the board switches
between them by one rule:

| A cable to a computer is | Role | What works |
| --- | --- | --- |
| plugged in | device | the USB network (`192.168.42.1`: SSH, web page, updates) and MTP |
| absent | host | the Wi-Fi module; the USB network is gone |

The two never work at the same time. On the ground with a cable the board
is reached over USB; in the air there is no cable and the port belongs to
Wi-Fi.

## Who decides

`odin-usbmode` (`/usr/sbin/odin-usbmode`, service `usbmode`, start order
45), a small ucode daemon. It looks at one input, "is a cable present",
twice a second, and changes the role when two readings in a row disagree
with the current one.

```mermaid
stateDiagram-v2
    [*] --> Device: boot (kernel default)
    Device --> Host: no cable for two readings
    Host --> Device: cable for two readings
    Device: Device — gadget and DHCP server run
    Host: Host — Wi-Fi module on the bus
```

The port starts as a device and the daemon leaves that role only when it
is sure there is no cable. A board whose software is broken, or whose
cable input cannot be read, therefore stays reachable over the connector.

What a change does, in this order:

| To host | To device |
| --- | --- |
| stop `dhcp` (the USB network's DHCP server) | switch the mux to the connector |
| stop `usbgadget` (network and MTP) | set the controller's role to device |
| switch the mux to the Wi-Fi module | start `usbgadget` |
| set the controller's role to host | start `dhcp` |

If the kernel has no role switch, the daemon does not touch the gadget and
the port stays a device; the service then ends at start-up with a warning.
The current role is in `/tmp/run/usb-mode` (`device` or `host`).

The Wi-Fi manager does not talk to this daemon. It waits for the Wi-Fi
interface, which exists only while the port is a host with the module on
it, and starts over when the interface goes away. Wi-Fi is described in
[design.md](design.md), "Wi-Fi".

## Where "cable present" comes from

`/etc/odin/usbmode.json`, a board file. Without it the bench default
below applies.

```json
{ "cable": { "value_file": "/sys/class/gpio/gpioN/value" },
  "mux_file": "/sys/class/gpio/gpioM/value" }
```

| Key | Meaning |
| --- | --- |
| `cable.value_file` | a file that reads `1` with a cable and `0` without, in practice a GPIO on the connector's VBUS. If it cannot be read the cable counts as present |
| `cable.active_low` | `true` if the file reads the other way round |
| `cable.absent_file` | for a board that cannot sense the cable (default `/run/usb-host`): the cable counts as present unless this file exists |
| `mux_file` | optional, a GPIO value file of an external USB switch: `0` selects the connector, `1` the Wi-Fi module |
| `poll_ms`, `settle` | how often the input is read (500) and how many readings must agree (2) |

A board with its own Wi-Fi module needs two things in hardware: a way to
see the cable (VBUS of the connector on a GPIO), and a switch for the data
lines between the connector and the module. No board in this tree has
them yet, so no board installs the file.

## On a board without cable sensing

The Milk-V Duo 256M has one USB-C connector and nothing that senses the
cable, so the role is chosen by hand:

```sh
touch /run/usb-host        # host until the file is removed
echo 60 > /run/usb-host    # host for 60 seconds, then back to device
rm /run/usb-host           # back to device
cat /tmp/run/usb-mode      # the current role
```

The timed form is for trying host mode over SSH on the USB network: the
connection drops, and the port comes back as a device by itself.

In host mode this board's connector does not supply power, so a module on
it needs its own 3.3 V, with a capacitor close to its supply pins. And
the only ways in are then the serial console and Wi-Fi (SSH and the web
page answer there too).

## Kernel

Mainline's `dwc2` driver in dual-role mode (`CONFIG_USB_DWC2_DUAL_ROLE`),
with a role switch in the device tree:

```dts
&usb {
	dr_mode = "otg";
	usb-role-switch;
	role-switch-default-mode = "peripheral";
};
```

The role is then a file, `/sys/class/usb_role/*/role`, which takes
`device` or `host`. The vendor 5.10 kernel has its own file,
`/proc/cviusb/otg_role`; the daemon uses whichever exists.

Our kernel branch carries three changes to the driver for this
controller, without which the switch does not work on the SG2002:

- the PHY's mode is set together with the role;
- an OTG interrupt that fires continuously after the switch is masked;
- DMA is used, which mainline switches off for this chip. As a host, a
  storage device reads at 34 MB/s, before at 1.4. As a device, the USB
  network carries 38 MB/s from the board (14.5 before) with the processor
  39 % busy (87 % before), and 32 MB/s to it (20 before).

## State

Tested on the Milk-V Duo 256M (Cortex-A53 image, Linux 7.3.11): both
directions of the switch, repeatedly, by hand; the gadget and its DHCP
server come back; a Wi-Fi module works in host mode.

Not tested: cable detection by a GPIO, an external switch (`mux_file`),
the vendor 5.10 kernel's role file.

Known: at a role change the controller raises a burst of interrupts
(about a million within the change). Harmless for Linux; to be looked at
before the real-time core shares the chip in flight.
