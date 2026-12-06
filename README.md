# odin-os

Runtime environment for the Odin flight controller: a Buildroot external tree
that builds the bootloader, kernel, root filesystem and update system for
Sophgo CV1800B / SG2002 boards. The flight stack itself lives in `odin-fc`.

Status: runs on the Milk-V Duo (CV1800B) and boots on the Duo 256M
(SG2002) in both RISC-V and Cortex-A53 mode. On the Duo it boots from our own boot chain,
updates itself over USB with A/B slots, and the camera-to-encoder path
works from test programs. On the Duo 256M in Cortex-A53 mode, the target,
it runs mainline Linux 7.3 with the vendor video stack: camera to H.265
or H.264 over RTSP, JPEG, and the NPU. The small core's firmware is not
started yet.
Details in `docs/design.md`, "Implementation status".

## Layout

| Path | Contents |
| --- | --- |
| `buildroot/` | Upstream Buildroot, submodule pinned to a release |
| `configs/` | One defconfig per board |
| `board/` | Per-board files: device tree, memory map, SD card layout |
| `patches/` | Patches for components we do not fork |
| `package/` | Packages for the vendor components and our own tools |
| `container/` | Build container: Buildroot host dependencies and the vendor toolchains |
| `docs/` | Design and documentation; start with `docs/design.md`. Boot chain: `docs/bootloader.md`. Init and services: `docs/init.md`. Scripting rules: `docs/scripting.md`. Video: `docs/video.md` |

## Sources

The kernel, first-stage loader and FreeRTOS support come from forks of
Sophgo's repositories, and U-Boot from mainline with our board patches.
All are fetched at pinned commits: `vooon/odin-linux`, `vooon/odin-u-boot`,
`vooon/odin-fsbl`, `vooon/odin-freertos`.

To build a component from a local clone during development, set its
`<PKG>_OVERRIDE_SRCDIR` in `local.mk` (not tracked).


## Building

Builds run in a container that holds Buildroot's host dependencies and the
toolchains. `build.sh` wraps it, with podman or docker:

```sh
./build.sh                          # full build of the default board (milkv_duo)
./build.sh list                     # board configurations
./build.sh milkv_duo linux-rebuild  # any Buildroot target for a board
./build.sh shell                    # shell in the container
./build.sh container                # build the container image locally
```

The results are in `output/<board>/images/`: `sdcard.img` for a new card
and `odin-os-<board>.swu` for updating a running board through its web
page. Without a local image the script pulls the one CI publishes,
`ghcr.io/vooon/odin-os-builder`.

## Getting the tree

```sh
git clone --recurse-submodules --shallow-submodules <this repo>
```

## Licence

The Buildroot recipes, configuration and scripts in this repository are
licensed under the GNU General Public License, version 2 or (at your option)
any later version; see `LICENSE`. As in Buildroot itself, this covers the
build recipes and not the software they build: each package keeps its own
licence, and a patch to a package is under that package's licence. A
directory holding a separate program may state a different licence in its
own files.

Built images contain binary components from Sophgo that have no source
and no stated licence: the ISP algorithm objects and the video encoder
firmware (listed in [docs/video.md](docs/video.md), "What is closed").
The build fetches them from Sophgo's public repositories; nothing of them
is stored here. The terms for passing a built image on are therefore
unknown.

Please also read `ETHICAL_USE.md`: a request from the author, not a licence
condition.
