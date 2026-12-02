# odin-os design

Status: mostly design. What exists is stated under "Implementation
status" at the end; everything else is not built or tested, and items
marked **Open** are unverified assumptions.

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

| Partition | Contents |
| --- | --- |
| boot (FAT, also listed in the MBR) | `fip.bin` |
| kernel A / B | kernel FIT image |
| firmware A / B | small-core firmware image |
| rootfs A / B | read-only root filesystem (EROFS, LZ4) |
| data | configuration, logs, recordings; 64 MB in the image, grown to the card's size at first boot |

The root filesystem is EROFS compressed with LZ4HC: LZ4 is the one
algorithm EROFS has in the 5.10 kernel, and unpacking it costs almost
nothing. The boot command does not name the filesystem type, so the
kernel recognises it; SquashFS stays in the kernel so that a slot written
by an older image still starts.

Only `data` is writable. Its layout:

| Path | Contents |
| --- | --- |
| `/data/etc` | configuration that must survive updates; `/etc/dropbear` links to `/data/etc/dropbear` (SSH host keys) |
| `/data/var/lib` | state the system keeps for itself: random seed, time of the last run |
| `/data/rec` | recordings; visible to a USB host over MTP, read-write |
| `/data/log` | logs; visible over MTP, read-only |

`S00data` creates the directories at boot and moves files from the older
top-level places. The U-Boot environment is stored redundantly at
raw offsets or in its own partitions, not as a file on FAT.

## Updates

- The updater is separate from the flight controller software. A broken
  controller release must not be able to break updating or rollback.
- The updater is SWUpdate. It needs no signature, has a small web server
  with an upload page, and writes an upload straight into the inactive
  slot. Kernel, firmware and rootfs form one slot group. The U-Boot
  variables it sets are the ones the boot script reads (`BOOT_ORDER`,
  `BOOT_A_LEFT`, `BOOT_B_LEFT`).
- Primary path: connect USB and open the board's web page. The USB port
  is a network device (NCM) plus MTP for recordings and logs; the board
  hands the host an address with a one-client DHCP server. SSH on that
  network is the console. The board needs no internet connection.
- The same web page is reachable over Wi-Fi when the board is on a
  network. An agent of our own may later replace or sit beside
  SWUpdate's page (captive portal, status, logs).
- Update bundles are published as static files.
- A new slot is marked good only after a health check that includes the
  small core. Otherwise the U-Boot try counter falls back to the previous
  slot. Installing is refused while the aircraft is armed.
- No update in the air: our own agent serves the web page and refuses an
  upload, and a reboot, while the small core reports "armed". SWUpdate
  then runs without its own web server and takes the upload from the
  agent. A command reports the small-core status for scripts and people.
  Access over SSH is not gated: it is a bench tool.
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
present. The board codename is the same string the update description
uses for hardware compatibility.

**Commands provided by the flight stack**, called by the updater:

- health: is the firmware running correctly (used to mark a slot good);
- build: which firmware build is loaded;
- safe to restart: never while armed.

Loading an image into the small core's memory and resetting that core is
a platform mechanism and lives here, in `odin-os`; it asks the flight
stack for permission first. A reload without reboot is for development.

**Open:** where a board reads its own codename from (device tree on
development boards; straps or a value written at assembly on a custom
board); whether a running small core can be reset and restarted while
Linux keeps running.

## Sources

| Component | Repository | Branch |
| --- | --- | --- |
| Kernel | `vooon/odin-linux` (fork of `sophgo/linux_5.10`) | `odin-5.10` |
| U-Boot | `vooon/odin-u-boot`: mainline U-Boot plus our board support | `odin-2026.10` (`odin-2021.10` is the retired vendor line) |
| First-stage loader | `vooon/odin-fsbl` (fork of `sophgo/fsbl`) | `odin-dev` |
| FreeRTOS support | `vooon/odin-freertos` (fork of `sophgo/freertos`) | `odin-dev` |
| Buildroot | upstream release, submodule | |

In each fork `sg200x-dev` mirrors Sophgo's releases unchanged. Other
vendor components are fetched from Sophgo's repositories at pinned commits
without a fork. Sophgo's repositories contain no Milk-V Duo board files;
device trees and memory maps for those boards live in `board/` here.

Linux, the bootloaders and userspace are built with a mainline toolchain
(Bootlin's GCC 16 with musl), userspace for the T-Head instruction
extensions of the C906. The vendor sources needed small changes for it;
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
| `fip.bin` (loader, OpenSBI, U-Boot, no small-core image) | boots on the Milk-V Duo: brings a stock vendor kernel from the SD card up to SSH |
| Root filesystem on the board | boots to a login prompt on the Milk-V Duo from a hand-made hybrid GPT test card, still with a stock vendor kernel |
| Kernel from `odin-linux`, SD image generation | works on the Milk-V Duo |
| A/B slots in U-Boot (attempt counters, fallback) | works |
| USB gadget: network + MTP, SSH | network and SSH work; MTP enumerates, not load-tested |
| SWUpdate fed by `odin-agent`: upload, A/B switch, reboot on request | works |
| Refusal while armed | works against a stand-in; the real core status does not exist yet |
| procd as init with ucode start-up scripts | works on the Milk-V Duo |
| Video: sensor, ISP, scaler, H.264 encoder | works on the Milk-V Duo from a test program (1080p in, 720p out, 30 fps); not integrated |
| Health check, small-core start | not started |

How the boot binary is built: Buildroot's own `uboot` and `opensbi`
packages build our U-Boot branch and upstream OpenSBI 1.9 with one patch
(Sophgo's SBI calls that reset the small core, which the vendor kernel
uses); `package/odin-fsbl` builds the loader and packs `fip.bin`. U-Boot
is mainline 2026.10 with three patches of ours: the image header the
loader requires, the board's pin functions (the vendor kernel has no
pinctrl driver) and a fix for SD writes. It is configured from mainline's
`milkv_duo_defconfig` plus `board/milkv_duo/u-boot/odin.config`, and the
A/B boot script is the default environment in
`board/milkv_duo/u-boot/odin.env`. OpenSBI gets U-Boot's device tree,
which is the upstream one. Boots on the Milk-V Duo. Sophgo's system
suspend is not carried over, and the small-core calls have not been
exercised. The vendor kernel has no board support of its own, so
`board/board.mk` copies the board's device tree and memory map header
into its source tree first.
`patches/` holds patches for components we do not fork.
