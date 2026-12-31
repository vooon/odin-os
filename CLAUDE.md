# CLAUDE.md

Guidance for Claude Code when working in this repository.

## What this is

`odin-os` is the runtime environment of the Odin flight controller: a
Buildroot external tree (`BR2_EXTERNAL`, name `ODIN`) for Sophgo CV1800B and
SG2002 boards. It produces the boot binary, kernel, root filesystem, SD card
image and update bundles. The flight stack is a separate project (`odin-fc`).

Read `docs/design.md` first. It is the design of the boot chain, SD layout,
update system and the contract with the firmware, with open questions marked.

This repository is public. Do not put bench notes, credentials, personal
details or unpublished third-party material here.

## Layout

| Path | Contents |
| --- | --- |
| `buildroot/` | Upstream Buildroot, submodule pinned to a release tag. Never edit it; bump the tag instead |
| `configs/` | One `<board>_defconfig` per board, and only one: no variants of a board. The Duo 256M has two while the A53 is brought up, one per main core; the RISC-V one goes when the A53 one has caught up |
| `board/<board>/` | Device tree, memory map, SD layout, overlays |
| `board/common/<chip>/` | Files shared by all boards of a chip family |
| `board/common/rootfs-overlay/` | Files added to the root filesystem, among them the start-up scripts in `etc/init.d` (ucode programs for procd) |
| `board/board.mk` | Hooks that copy board files into the kernel sources before they build |
| `patches/<package>/` | Patches for components we do not fork (Buildroot global patch directory) |
| `package/` | Our packages: vendor components and our own tools |
| `container/` | Build container: Buildroot host dependencies and the vendor toolchains |
| `docs/` | Public documentation of the OS |

## Building

Builds run in the container, locally and in CI, so both use the same tools.

```sh
./build.sh                          # default board, full build
./build.sh <board> [make targets]   # e.g. ./build.sh milkv_duo linux-rebuild
./build.sh list                     # board configurations
./build.sh shell                    # shell in the container
./build.sh container                # build the container image locally
```

The script applies `<board>_defconfig` and runs Buildroot with
`O=output/<board>`. CI calls the same script.

The published image is `ghcr.io/vooon/odin-os-builder`. Toolchains are in
`/opt/toolchains`: `riscv64-linux-musl-gcc16` and `aarch64-linux-musl-gcc16`
(Bootlin's GCC 16.2) build everything; `ODIN_TOOLCHAIN_LINUX` and
`ODIN_TOOLCHAIN_ELF` point at the vendor's RISC-V toolchains, kept for the
small core and vendor binaries.

To build a component from a local clone, set `<PKG>_OVERRIDE_SRCDIR` in
`output/<board>/local.mk` (not tracked). `build.sh` mounts the sibling
clones `odin-linux`, `odin-u-boot`, `odin-fsbl`, `odin-freertos` and
`odin-fc` at `/src/<name>`; other clones are not mounted.

## Rules

- Changes to the kernel, video modules, U-Boot, loader, FreeRTOS, wpad,
  the Wi-Fi driver, ubox and the parameter store go into their own
  repositories (see `docs/design.md`, "Sources"), not into patches here.
  Packages here pin a commit of the fork.
- Do not fork or patch Buildroot itself; override in `package/`.
- Recipes and scripts are GPL-2.0-or-later. A directory holding a separate
  program states its own licence. Use SPDX headers in new files.
- Record whether a statement is built and tested, read from source, or an
  assumption. Keep `docs/design.md` current: replace superseded statements,
  do not append to them.
- RAM is the scarce resource, storage is not: Linux has about 160 MB on the
  SG2002 and shares it with video pipelines and NPU models in flight. Weigh
  an addition by the memory it holds while running, not by its size in the
  image. Give a new daemon's resident memory and a kernel module's size in
  the pull request. Build optional drivers as modules and load them on
  demand; do not start a service that is not needed yet.
- C++ is C++26, with no cap: every board configuration builds with our own
  GCC 16 toolchain, so write to the newest standard and use what the
  language offers. Do not hold code to an older standard for the sake of
  some other compiler.
- The update path must stay independent of the flight stack: nothing in the
  updater may depend on the controller or on the message schema.
- Never write to a board's flash, and do not rewrite an SD card, without the
  owner's explicit go-ahead.
