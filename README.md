# odin-os

Runtime environment for the Odin flight controller: a Buildroot external tree
that builds the bootloader, kernel, root filesystem and update system for
Sophgo CV1800B / SG2002 boards. The flight stack itself lives in `odin-fc`.

Status: skeleton only, nothing builds yet.

## Layout

| Path | Contents |
| --- | --- |
| `buildroot/` | Upstream Buildroot, submodule pinned to an LTS release |
| `configs/` | One defconfig per board |
| `board/` | Per-board files: device tree, memory map, SD card layout |
| `package/` | Packages for the vendor components and our own tools |

## Sources

The kernel, U-Boot, first-stage loader and FreeRTOS support come from forks of
Sophgo's repositories, fetched at pinned commits:
`vooon/odin-linux`, `vooon/odin-u-boot`, `vooon/odin-fsbl`, `vooon/odin-freertos`.

To build a component from a local clone during development, set its
`<PKG>_OVERRIDE_SRCDIR` in `local.mk` (not tracked).

## Getting the tree

```sh
git clone --recurse-submodules --shallow-submodules <this repo>
```
