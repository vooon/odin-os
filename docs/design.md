# odin-os design

Status: the boot chain, card layout, updates, init and the video path are
built and run on the Milk-V Duo; the small core's firmware and everything
that depends on it are design only. "Implementation status" at the end
says which is which, and items marked **Open** are unverified
assumptions.

`odin-os` is the runtime environment of the Odin flight controller: boot
chain, kernel, root filesystem, update system and USB access. The flight
stack (`odin-fc`: real-time firmware and the Linux-side controller) is a
separate project that this system carries and updates.

## Hardware model

One Sophgo SoC (CV1800B for early work, SG2002 as the target) with two
cores that matter here:

- the main core runs Linux: video, vision, radio links, updates;
- the small core runs the real-time flight firmware and keeps flying if
  Linux fails. A chip reset stops both, so the system never reboots in
  flight.

Storage is one SD card. There is one USB port: device mode by default,
host mode for a USB Wi-Fi module.

## Boot chain

Boot ROM → first-stage loader (DDR setup) → OpenSBI → U-Boot → Linux.
The stages, their sources and what we found while replacing the vendor
pieces are described in [bootloader.md](bootloader.md).

- The first-stage loader, OpenSBI and U-Boot are packed into one initial
  binary, `fip.bin`. It is not redundant and is expected to change rarely.
- The loader does not start the small core. `fip.bin` is packed without a
  small-core image, a case the loader supports.
- U-Boot selects the active slot, checks the firmware image in it, starts
  the small core from it, arms the watchdog, and boots the kernel as a FIT
  image read from its partition.
- The boot ROM reads only the MBR: tested on the Milk-V Duo, a pure GPT
  card does not boot. The card therefore carries a hybrid MBR with one
  entry for the FAT boot partition; U-Boot and Linux use the GPT.
- **Open:** starting the small core from U-Boot has not been tried.

## SD card layout

GPT with a hybrid MBR entry for the boot partition, in this order:

| Number | Partition | Size | Contents |
| --- | --- | --- | --- |
| 1 | boot (FAT, also listed in the MBR) | 16 MB | `fip.bin` |
| 2 | env | 1 MB | U-Boot environment, two copies |
| 3, 4 | kernel A / B | 8 MB each | kernel FIT image |
| 5, 6 | firmware A / B | 4 MB each | small-core firmware image (empty at present) |
| 7, 8 | rootfs A / B | 128 MB each | read-only root filesystem (EROFS, LZ4) |
| 9 | data | rest of the card | configuration, logs, recordings; 64 MB in the image, grown at first boot |

The layout is `board/common/genimage.cfg`; the boot script and the update
description use the same partition numbers.

The root filesystem is EROFS compressed with LZ4HC: LZ4 is the one
algorithm EROFS has in the 5.10 kernel, and unpacking it costs almost
nothing. The boot command does not name the filesystem type, so the
kernel recognises it; SquashFS stays in the kernel so that a slot written
by an older image still starts.

Only `data` is writable. Its layout:

| Path | Contents |
| --- | --- |
| `/data/etc` | configuration that must survive updates; `/etc/dropbear` links to `/data/etc/dropbear` (SSH host keys and `authorized_keys`) |
| `/data/var/lib` | state the system keeps for itself: random seed, time of the last run |
| `/data/rec` | recordings; visible to a USB host over MTP, read-write |
| `/data/log` | logs; visible over MTP, read-only |
| `/data/opt` | additions made on a running board; `/data/opt/share/ucode` is searched for script modules ([scripting.md](scripting.md)) |
| `/data/isp-tool` | work directory of the camera tuning daemon ([video.md](video.md)) |

The `boot` start-up script creates the first four at boot. The U-Boot
environment is stored twice in its own partition, not as a file on FAT.

## Updates

- The updater is separate from the flight controller software. A broken
  controller release must not be able to break updating or rollback.
- The updater is SWUpdate. It needs no signature and writes an upload
  straight into the inactive slot. Kernel, firmware and rootfs form one
  slot group. The U-Boot variables it sets are the ones the boot script
  reads (`BOOT_ORDER`, `BOOT_A_LEFT`, `BOOT_B_LEFT`).
- The web page and its API are our own agent, `odin-agent`. It streams an
  upload into SWUpdate, which runs without a web server of its own.
- Primary path: connect USB and open the board's web page. The USB port
  is a network device (NCM) plus MTP for recordings and logs; the board
  hands the host an address with a one-client DHCP server. SSH is the
  console, on that network and on Wi-Fi; logins are by key only, with the
  keys in `/data/etc/dropbear/authorized_keys`. The board needs no internet connection. A
  serial console exists for bring-up; where it is on each board is in
  [bootloader.md](bootloader.md).
- The same web page is meant to be reachable over Wi-Fi when the board is
  on a network (no Wi-Fi yet).
- A board's name is the first `compatible` string of its device tree
  (`milkv,duo`). An update file lists the boards it is for, and the
  updater refuses a file that does not list the board it runs on. The
  list is made at build time from every device tree in the kernel image,
  so one image can serve several revisions of a board, each with its own
  device tree and name. Tested on the Milk-V Duo: a file for other boards
  is refused before anything is written; a file listing two boards, this
  one among them, installs.
- The device tree comes from the installed image, so today the check
  protects a correctly set-up board against a wrong download and does not
  detect a wrong first card. It becomes a hardware check once U-Boot
  chooses the device tree from something on the board (see the open
  question under "Contract with the firmware").
- Update bundles are published as static files.
- A new slot is marked good only after a health check that includes the
  small core. Otherwise the U-Boot try counter falls back to the previous
  slot. Installing is refused while the aircraft is armed.
- No update in the air: the agent refuses an upload, and a reboot, while
  the small core reports "armed". A command reports the small-core status
  for scripts and people. Access over SSH is not gated by that status:
  it is a bench tool.
- A "hold" flag disables automatic rollback for debugging a bad slot.
- Time: the system clock is UTC. There is no battery-backed clock, so
  the time of the previous run is restored at boot from the data
  partition, and the agent takes the browser's time when its page is
  opened. The clock never goes backwards between runs.
- **Open:** how phones treat a USB
  network device; whether updates should be signed after all.
- Dropped: RAUC (insists on signed bundles, heavier dependencies) and
  adb (no current daemon builds on the vendor toolchain; the 2013 one in
  Buildroot does not work with current hosts).

## Init and services

Init is OpenWrt's procd, with ubus as the message bus and logd for the
log. Every daemon is a supervised instance, and a start-up script is a
small ucode program. The boot sequence, the script interface and the list
of services are in [init.md](init.md).

## Contract with the firmware

The OS handles the firmware image without knowing anything about the
flight stack's internal messaging.

**Image format: a FIT image**, the same container the kernel uses (agreed,
not implemented: firmware loading has not been started). U-Boot already
verifies FIT hashes and takes the load address from the image, so the boot
loader needs no parser of our own, and the updater reads the same
properties on Linux before installing.

| Property | Purpose |
| --- | --- |
| version, commit, branch, build date | build identity |
| modified-tree flag | marks a development build |
| board codename and revision | refuse an image built for another board |
| load address and entry point | the small-core memory region differs per board |
| SHA-256 hash of each image | detects corruption |

One FIT can hold several images. The small-core program is the only one
at present; a program for another processor of the chip (the SG2002's
8051) would be one more image in the same file.

The firmware binary also carries a small build-identity block, so that
the running core can report which build it is without reading the FIT.

The hash guards against corruption only; updates are not signed at
present. The board codename is the device tree's first `compatible`
string, the one the update description lists.

**Commands provided by the flight stack**, called by the updater:

- health: is the firmware running correctly (used to mark a slot good);
- build: which firmware build is loaded;
- safe to restart: never while armed.

Loading an image into the small core's memory and resetting that core is
a platform mechanism and lives here, in `odin-os`; it asks the flight
stack for permission first. A reload without reboot is for development.

**Open:** how U-Boot tells board revisions apart on a custom board, to
pick the matching device tree from the kernel image (straps, or a value
written at assembly); development boards have one device tree per image; whether a running small core can be reset and restarted while
Linux keeps running.

## Sources

| Component | Repository | Branch |
| --- | --- | --- |
| Kernel | `vooon/odin-linux` (fork of `sophgo/linux_5.10`) | `odin-5.10` for the RISC-V boards; `odin-7.3`, mainline 7.3 plus our device trees, for the Cortex-A53 board |
| Video modules | `vooon/odin-osdrv` (fork of `sophgo/osdrv`) | `odin-7.3`, the port to mainline, for the Cortex-A53 board; the RISC-V boards build Sophgo's repository directly |
| U-Boot | `vooon/odin-u-boot`: mainline U-Boot plus our board support | `odin-2026.10` (`odin-2021.10` is the retired vendor line) |
| First-stage loader | `vooon/odin-fsbl` (fork of `sophgo/fsbl`) | `odin-dev` |
| FreeRTOS support | `vooon/odin-freertos` (fork of `sophgo/freertos`) | `odin-dev` |
| Buildroot | upstream release, submodule | |

In the forks of Sophgo's repositories `sg200x-dev` mirrors Sophgo's
releases unchanged; the U-Boot branch is based on a mainline release tag.
Other
vendor components are fetched from Sophgo's repositories at pinned commits
without a fork. Sophgo's repositories contain no Milk-V Duo board files;
device trees and memory maps for those boards live in `board/` here.

Linux, the bootloaders and userspace are built with a mainline toolchain
(Bootlin's GCC 16 with musl), userspace for the T-Head instruction
extensions of the C906. Boards that run Linux on the SG2002's Cortex-A53
use the same toolchain for ARM64, also with musl. Sophgo's closed ISP
objects for ARM64 were compiled against glibc but link and run in the
musl system (see `docs/video.md`). The vendor sources needed small changes for it;
they are in our forks. The vendor's bare-metal GCC 10.2 stays in the build
container for the small core's firmware, and its Linux toolchain for
whatever vendor binary libraries may need it later.

The C906 traps on `fence.tso`, a memory-ordering instruction that current
GCC emits for some C++ atomic operations (reference counts of
`shared_ptr`, for one); a program dies with "Illegal instruction". The
board configuration therefore compiles with `-mno-fence-tso`. The
toolchain's own prebuilt `libstdc++` still contains the instruction; the
complete cure is to emulate it in OpenSBI, as upstream OpenSBI does since
1.1. We build upstream OpenSBI, and a test program executing the
instruction runs on the board; the flag stays, since each emulated
instruction costs a trap.

## Video path

The camera, ISP, scaler and encoder are driven by Sophgo's own kernel
modules and libraries, built from source with our toolchain. Packages,
closed parts, memory and usage are described in [video.md](video.md).

## Implementation status

| Part | State |
| --- | --- |
| Build container, CI | working |
| `fip.bin` (loader, upstream OpenSBI, mainline U-Boot, no small-core image) | works on the Milk-V Duo |
| Kernel from `odin-linux`, root filesystem, SD image generation | works on the Milk-V Duo |
| A/B slots in U-Boot: slot choice, attempt counters | works; fallback from a slot that does not come up was tested with the earlier vendor U-Boot, not again since the move to mainline |
| USB gadget: network + MTP, SSH | network and SSH work; MTP enumerates, not load-tested |
| SWUpdate fed by `odin-agent`: upload, A/B switch, reboot on request, refusal of another board's file | works |
| Refusal while armed | works against a stand-in; the real core status does not exist yet |
| procd as init with ucode start-up scripts | works on the Milk-V Duo |
| Video: sensor, ISP, scaler, H.264 encoder | works on the Milk-V Duo from a test program (1080p in, 720p out, 30 fps); not integrated |
| Milk-V Duo 256M (SG2002), RISC-V mode | boots to SSH and the agent with the same image layout; pin functions set by U-Boot; camera to H.265 over RTSP works through the tuning daemon (1080p30, GC2083); updates and the header's interfaces not tried yet |
| Milk-V Duo 256M (SG2002), Cortex-A53 mode | chosen as the target. Board `milkv_duo_256m_a53` boots to SSH, the agent and SWUpdate: loader built for ARM, Sophgo's binary ARM Trusted Firmware, our ARM port of mainline U-Boot, mainline Linux 7.3 with the device tree in the kernel fork, musl. Video works with the vendor modules ported to 7.3: camera to H.265 and H.264 over RTSP (1080p30, GC2083), JPEG and MJPEG from a test program. The NPU runs a face detector through Sophgo's open runtime, built outside this tree and not packaged yet. Updates through the agent work in both directions between the slots. The console is UART2 on header pins 6 and 7, because UART0 is kept for the control receiver; from Linux, UART0 (CRSF at 1562500 baud) and SPI2 (an inertial sensor and a barometer) were read on the header as a wiring test, both meant for the real-time core later. The small-core mailbox is not in its kernel configuration yet. Known fault: U-Boot passes the full 256 MB to Linux, including the 2 MB set aside for the small core's firmware; to fix before that core is started. Its update files carry the board name `milkv,duo256m-a53`, so the two modes do not accept each other's updates |
| Health check, small-core start | not started |

How the boot binary is built and what our patches are is in
[bootloader.md](bootloader.md). The vendor kernel has no board support of
its own, so `board/board.mk` copies the board's device tree and memory map
header into its source tree first.
`patches/` holds patches for components we do not fork.
