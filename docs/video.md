# Video path

How camera capture, the ISP, the scaler and the H.264 encoder are provided
in the image. The overall design is in [design.md](design.md).

## Approach

The chips have no V4L2 driver in this kernel line. Capture and encoding go
through Sophgo's own stack: out-of-tree kernel modules and a set of
userspace libraries (the "MPI" interface) that talk to them through device
nodes. Both are built here from Sophgo's public sources with the same
toolchain as the rest of the image.

```mermaid
flowchart LR
    sensor[Sensor] -- MIPI --> vi["Capture and ISP (vi)"]
    vi --> vpss["Scaler (vpss)"]
    vpss --> venc["Encoder (venc)"]
    venc --> out[H.264 stream]
```

## Packages

| Layer | Package | Source | Installed to |
| --- | --- | --- | --- |
| Kernel modules | `sophgo-osdrv` | `sophgo/osdrv`; with `BR2_PACKAGE_SOPHGO_OSDRV_MAINLINE` our fork `vooon/odin-osdrv` | `/lib/modules/<version>/video/` |
| Encoder firmware | `sophgo-osdrv`, option `BR2_PACKAGE_SOPHGO_OSDRV_VCODEC_FIRMWARE` | two files from `sophgo/ramdisk` | `/usr/share/fw_vcodec/coda980.bin` (H.264), `monet.bin` (H.265) |
| Libraries | `sophgo-mpi` | `sophgo/cvi_mpi`, `sophgo/isp`, `sophgo/SensorSupportList` | `/usr/lib` |
| Sensor tuning file | `sophgo-mpi`, option `BR2_PACKAGE_SOPHGO_MPI_TUNING` | one file from `milkv-duo/duo-buildroot-sdk` | `/usr/share/sophgo-mpi/` |
| RTSP server | `sophgo-rtsp` | `sophgo/cvi_rtsp`, on Buildroot's `live555` | `/usr/lib` |
| NPU runtime | `sophgo-cviruntime` | `sophgo/cviruntime`, `cvikernel`, `cvibuilder`, `flatbuffers` | `/usr/lib` (`libcviruntime`, `libcvikernel`), headers and `cviruntime.pc` for the build, optionally `/usr/bin/npu_test` |
| Tuning daemon | `sophgo-isp-tool` | `sophgo/isp` (same download as the libraries) | `/usr/bin/isp_tool_daemon`, `/usr/bin/isp-tool`, `/usr/share/isp-tool/` |

Sophgo's sources are fetched at pinned commits of their `sg200x-dev`
branches, our fork of the modules at a commit of its `odin-7.3` branch,
all with checksums. `sophgo-mpi` lays the three repositories out the way
Sophgo's manifest does (`sophgo/sophpi`, `scripts/subtree.xml`): `isp` at
`modules/isp`, `SensorSupportList` at `component/isp`.

Options:

- `BR2_PACKAGE_SOPHGO_OSDRV_CHIP`: `cv180x` (CV1800B) or `cv181x`
  (CV181x, SG2000, SG2002). `sophgo-mpi` follows it.
- `BR2_PACKAGE_SOPHGO_MPI_SENSORS`: sensor directories from
  `SensorSupportList` to build, each as `libsns_<model>.so`. Default
  `gcore_gc2083`, the Milk-V camera module.

Patches in `patches/sophgo-osdrv/<version>/` and `patches/sophgo-mpi/` fix
what the current compiler rejects, including two real bugs in the
libraries.

## On mainline Linux

The Cortex-A53 board runs mainline Linux 7.3.11, which has none of what the
modules took from the vendor kernel. With
`BR2_PACKAGE_SOPHGO_OSDRV_MAINLINE` they are built from our fork,
`vooon/odin-osdrv`, branch `odin-7.3`. Tested on the Duo 256M from the
built image: H.265 and H.264 over RTSP at 1080p30, JPEG and MJPEG from a
test program, and the NPU. The libraries and the closed objects are the
same as on 5.10.

- Mainline has no ION allocator (removed in 5.11). The fork carries the
  vendor's as one more module, `cvi_ion`, loaded first through the
  module dependencies. Its memory is the region `ion@8b300000` in the
  kernel fork's `sg2002-odin-video.dtsi`, 75 MB; that file also holds
  the device nodes the modules bind to, with the vendor's bindings.
- Mainline switches off clocks nobody asked for, and the modules touch
  blocks without asking. The `base` module therefore keeps every clock
  listed in its device-tree node running: the whole video, encoder and
  NPU domain, as on the vendor kernel.
- The fork does not build on 5.10, and Sophgo's repository does not build
  on 7.3.
- The JPEG encoder must be handed single frames (`CVI_VPSS_GetChnFrame`,
  `CVI_VENC_SendFrame`); bound to the scaler it times out, on 5.10 as
  well.
- The NPU needs only `/dev/cvi-tpu0` and `/dev/ion` from the kernel.
  Sophgo's runtime (`sophgo/cviruntime` and its `cvikernel`) has its
  source published, without a licence file, and is the package `sophgo-cviruntime`: the two libraries, the
  headers and `cviruntime.pc` for programs built here, and with
  `BR2_PACKAGE_SOPHGO_CVIRUNTIME_TEST` the program `npu_test MODEL [N]`,
  which runs a model on a fixed input and prints the time per run and a
  checksum of the outputs. The package compiles the sources directly, as
  the four CMake projects would for the cv181x chips, with Sophgo's 2020
  copy of flatbuffers for the model file's schema, and carries one fix
  for musl. Models are not packaged.
- Measured: a face detector (768x432 input) takes about 10 ms per
  inference. A build made by hand from the same commits gave the same
  output on 5.10 and 7.3.7; the packaged `npu_test` on 7.3.11 takes
  9.69 ms, with identical outputs on every run.

## What is closed

| Part | Form | Role |
| --- | --- | --- |
| ISP algorithms: `libisp_algo`, `libae`, `libawb`, `libaf` | object files in `sophgo/isp`, one set per toolchain and chip | image processing modules, exposure, white balance, focus |
| `coda980.bin`, `monet.bin` | firmware binaries | run inside the H.264 and the H.265 encoder core |

The object files come prebuilt per vendor toolchain and link with ours
unchanged: the RISC-V musl set on the RISC-V boards, the ARM64 glibc set
on the Cortex-A53 board. There is no ARM64 musl set, but the glibc one
calls only standard C functions, so it is linked into our musl system as
it is. One prebuilt archive (the JSON library) refers to `strdup` by
glibc's internal name; the build renames that reference. Tested: the
camera gives a correctly exposed and coloured picture, so the exposure
and white balance objects run. The `isp` repository also has source
templates for replacing exposure, white balance and focus
(`algo/custom_*`). Everything else is compiled from source: the ISP
framework (`libisp`), capture, scaler, encoder interface, sensor drivers
and all kernel modules.

Neither `sophgo/ramdisk`, the library repositories nor the NPU runtime's
repositories carry a licence file; the packages are marked as not redistributable and nothing from
them is stored in this tree.

## Sensor tuning

The ISP needs a tuning file made for the sensor and lens: white balance,
colour matrix, noise reduction, lens shading. The libraries load
`/mnt/cfg/param/cvi_sdr_bin` unless the program names another file with
`CVI_BIN_SetBinName()`.

Sophgo publishes none for the GC2083; Milk-V's SDK has one for its camera
module. `BR2_PACKAGE_SOPHGO_MPI_TUNING` (default `cvi_sdr_bin_GC2083`)
downloads it from there, installs it to `/usr/share/sophgo-mpi/` and
links the default path to it. The file was made for an older ISP
version; the library notices and reads the parameters from the text copy
inside the file, with no measurable cost at start-up. Eleven newer
parameter groups are not in that text and stay at their defaults (extended
white-balance settings, focus, local black level, a colour table, the
AI noise reduction).

Milk-V's file was saved on a chip with three camera inputs. The vendor
loader mislocated the scaler and display settings in such a file when one
camera is in use, which showed as a uniform grey picture in programs that
apply them; `patches/sophgo-mpi/0003` fixes the loader.

### Making a tuning file

No tuning has been done here yet; these are notes for when a sensor and
lens are chosen for our own board. The board side runs (next section);
the PC tool is described from the vendor's documentation and has not
been tried.

The tool is Sophgo's **CviPQ Tool**, in two halves that talk over the
network:

| Half | What | Where |
| --- | --- | --- |
| PC | `CviPQTool.exe`: closed, Windows 7 64-bit or later, unzip and run, English interface (per the guide's screenshots). Live parameter editing, raw capture, calibration, import and export of the tuning file | `CviPQtool_20230306.zip` in [milkv-duo/accessories](https://github.com/milkv-duo/accessories/tree/master/CAM-GC2083/Software), linked from [Milk-V's tuning page](https://milkv.io/docs/duo/camera/tuning) |
| Board | `isp_tool_daemon` (the vendor starts it with `CviIspTool.sh 64M`; here `isp-tool`, below). It runs the whole pipeline itself, serves the picture over RTSP (the guide uses VLC as the viewer) and takes the tool's commands as JSON-RPC on TCP 5566 | source in `sophgo/isp`: `cv181x/isp-tool-daemon/`, `cv181x/isp-daemon2/` (protocol library), `common/raw_dump/` (raw frames for calibration). Milk-V has a prebuilt `isp_tool_daemon.tar.gz` beside the PC tool, built for their image |

Vendor documentation, all in English:

- PQ Tools User Guide: [html](https://doc.sophgo.com/cvitek-develop-docs/master/docs_latest_release/CV180x_CV181x/en/01.software/ISP/PQ_Tools_User_Guide/build/html/index.html), [pdf](https://doc.sophgo.com/cvitek-develop-docs/master/docs_latest_release/CV180x_CV181x/en/01.software/ISP/PQ_Tools_User_Guide/build/PQToolsUserGuide_en.pdf)
- ISP Tuning Guide (the procedure, module by module): [html](https://doc.sophgo.com/cvitek-develop-docs/master/docs_latest_release/CV180x_CV181x/en/01.software/ISP/ISP_Tuning_Guide/build/html/index.html), [pdf](https://doc.sophgo.com/cvitek-develop-docs/master/docs_latest_release/CV180x_CV181x/en/01.software/ISP/ISP_Tuning_Guide/build/ISPTuningGuide_en.pdf)
- ISP Development Reference (the parameters and the API): [html](https://doc.sophgo.com/cvitek-develop-docs/master/docs_latest_release/CV180x_CV181x/en/01.software/ISP/ISP_Development_Reference/build/html/index.html), [pdf](https://doc.sophgo.com/cvitek-develop-docs/master/docs_latest_release/CV180x_CV181x/en/01.software/ISP/ISP_Development_Reference/build/ISPDevelopmentReference_en.pdf)

### Running a tuning session

`sophgo-isp-tool` puts the board side in the image. Nothing starts it at
boot; on the board run

```sh
isp-tool
```

It loads the video modules, fills a work directory (`/data/isp-tool`, or
`$ISP_TOOL_DIR`) with default settings on first use, and runs
`isp_tool_daemon` in the foreground. Ctrl-C stops it and releases the
video memory. `isp-tool reset` puts the default settings back first.

```mermaid
flowchart LR
    subgraph PC
        tool[CviPQ Tool]
        player[VLC or ffplay]
    end
    subgraph Board
        daemon[isp_tool_daemon]
        pipe["Sensor, ISP, scaler, encoder"]
        daemon --- pipe
    end
    tool -- "JSON-RPC, TCP 5566" --> daemon
    daemon -- "RTSP, TCP 8554, /stream0" --> player
```

The board has no Ethernet; both connections go over the USB network link
(`192.168.42.1`). Check the picture without the tool:

```sh
ffplay -rtsp_transport tcp rtsp://192.168.42.1:8554/stream0
```

Settings in the work directory, all vendor formats:

| File | What |
| --- | --- |
| `cfg_64M.json` | the stream: codec (`"265"` or `"264"`), bit rate, buffer counts, RTSP port |
| `vc_param_64M.json` | encoder rate-control parameters |
| `config.ini` | log level, the sensor settings file, and optionally a tuning file to load instead of the default |
| `sensor_cfg.ini` | sensor model, I2C bus and address, MIPI lanes; comes from the board directory (`board/<board>/video/sensor_cfg.ini`) |

Measured on the Milk-V Duo with the defaults (GC2083, 1080p H.265, 2
Mbit/s): 30 fps at the viewer, 18.3 MB of video memory at peak, about
18 % of the CPU.

State: the daemon runs and streams; the port for the tool listens. The
Windows tool itself has not been connected yet.

How it is built, for when something breaks:

- `sophgo-mpi` builds the two libraries the daemon needs when
  `sophgo-isp-tool` is selected: `libcvi_ispd2` (the tool's protocol) and
  `libraw_dump` (raw frames for calibration). The first embeds a
  description of every tunable parameter, generated at build time from
  the headers by the vendor's Python script (needs `host-python-jinja2`).
- `sophgo-rtsp` builds Sophgo's RTSP server (`sophgo/cvi_rtsp`) on
  Buildroot's live555, with a patch for the current live555 interface.
  It can load Sophgo's AI library at run time for face detection; that
  library is not packaged and those options do nothing.
- `sophgo-isp-tool` compiles the daemon's three source files directly;
  the vendor Makefile also wants audio and the NPU runtime, which the
  code does not use.

Still to do before real tuning:

- Connect the Windows tool and confirm it accepts this daemon.
- Calibration needs physical targets: a colour chart, a uniform light
  field for lens shading, a covered lens for black level. The result
  belongs to one sensor and lens pair.
- A file exported from this daemon matches the ISP version in the image,
  which removes the fallback described above.

## Kernel modules

Nothing loads them at start-up. In dependency order:

```sh
for m in cv180x_vi cv180x_vpss cv180x_dwa cv180x_rgn cv180x_tpu cv180x_jpeg cvi_mipi_rx snsr_i2c; do
	modprobe $m
done
modprobe cvi_vc_driver MaxVencChnNum=9 MaxVdecChnNum=9
```

(The names carry the chip family; the list above is the one used on the CV1800B.) They create `/dev/cvi-*` and
`/dev/cvi_vc_*` and status files under `/proc/cvitek/` and
`/proc/mipi-rx`. The libraries log through syslog (`logread`).

The kernel is built without unwind tables because the module loader of
this kernel does not handle the relocation they need.

## Memory

Video buffers come from a region reserved in the device tree
(`ion_reserved` in the board's `.dts`), which Linux cannot use. On the
Milk-V Duo it is 20 MB of the 64 MB while the pipeline is being brought
up. Measured there, 1080p sensor to 720p H.264 without the NPU: 18.1 MB
in use.

| Buffer | Size |
| --- | --- |
| ISP working buffers (1080p) | 5.5 MB |
| Frame pool, three 720p buffers | 4.2 MB |
| Encoder: bitstream buffer | 4.2 MB |
| Encoder: two reconstructed frames | 2.9 MB |
| Encoder firmware and work buffers | 0.9 MB |
| ISP shared buffer, capture command queue | 0.4 MB |

With debugfs mounted, the current use is in
`/sys/kernel/debug/ion/cvi_carveout_heap_dump/summary`; the frame pools
are in `/proc/cvitek/vb`.

## Writing a program against the libraries

Headers are installed to `<staging>/usr/include/cvi_mpi` and there is a
pkg-config file, `cvi_mpi`. The vendor headers include each other both as
`"cvi_x.h"` and as `<linux/cvi_x.h>`, so they keep their own directory.

Rules learned on the bench:

- Stop the scaler group before tearing down capture and the system
  module. If a process exits with it still started, the scaler's kernel
  thread faults and the board needs a restart.
- With the scaler set "online" behind the ISP
  (`VI_OFFLINE_VPSS_ONLINE`), no full-size frame pool is needed; only the
  scaler's output size is allocated.
- H.264 Baseline profile cannot be combined with CABAC; the default
  (High) works.
- Without a tuning file the ISP runs on built-in defaults: heavy noise
  and a strong colour cast, and the noise roughly doubles the encoder's
  bit rate. See "Sensor tuning" above.

## Status

Works on the Milk-V Duo from a bench test program: GC2083 at 1080p,
scaled to 720p, H.264 at 30 fps; and from the vendor's tuning daemon,
1080p H.265 over RTSP. On the Duo 256M (SG2002, Cortex-A53, Linux 7.3)
the same daemon gives 1080p H.265 and H.264, and the NPU works from a
test program. Not done: a service that owns the pipeline, streaming out
of the board, sizing the memory region, and tuning for our own lens.
