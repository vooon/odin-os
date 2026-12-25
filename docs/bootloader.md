# Boot chain

How the board gets from power-on to Linux, where each stage comes from,
and what we learned while replacing the vendor pieces. The design reasons
(why one `fip.bin`, why A/B slots) are in [design.md](design.md).

Everything here was run on the Milk-V Duo (CV1800B) unless marked
otherwise.

## Stages

```mermaid
flowchart TD
    rom["Boot ROM (in the chip)"]
    fsbl["First-stage loader<br/>odin-fsbl: DDR set-up"]
    sbi["OpenSBI 1.9<br/>machine mode, 0x80000000"]
    uboot["U-Boot 2026.10<br/>supervisor mode, 0x80200000"]
    linux["Linux<br/>FIT image from the slot partition"]

    rom -->|"reads fip.bin from the FAT partition (MBR entry)"| fsbl
    fsbl -->|"loads both from fip.bin"| sbi
    sbi --> uboot
    uboot -->|"picks slot A or B, counts the attempt"| linux
```

| Stage | Source | Built by | In the image as |
| --- | --- | --- | --- |
| Boot ROM | in the chip, closed | | |
| First-stage loader | `vooon/odin-fsbl`, fork of `sophgo/fsbl`. Open, including the DDR set-up | `package/odin-fsbl` | first part of `fip.bin` |
| OpenSBI | upstream release 1.9 plus one patch in `patches/opensbi` | Buildroot's `opensbi` | "monitor" slot of `fip.bin` |
| U-Boot | `vooon/odin-u-boot`, branch `odin-2026.10`: mainline 2026.10 plus our board support (three patches for the Duo, the Duo 256M pin table, the port to the SG2002's Cortex-A53, the console on UART2) | Buildroot's `uboot` | "second loader" slot of `fip.bin` |
| Kernel | `vooon/odin-linux`: Sophgo's 5.10 on the RISC-V boards, mainline 7.3.11 on the Cortex-A53 board | Buildroot's `linux` | `kernel.itb` in partitions 3 and 4 |

The names Sophgo's loader uses come from ARM Trusted Firmware: the boot
ROM is BL1, the loader is BL2, the monitor slot is BL31, and U-Boot is
BL33 or `LOADER_2ND`.

## fip.bin

`fip.bin` is the only file on the FAT boot partition. `package/odin-fsbl`
builds the loader and then packs OpenSBI's `fw_dynamic.bin` and
`u-boot.bin` into it with the loader's `fiptool.py`. There is one copy and
no fallback, so it should change rarely.

- **No small-core image.** The loader can start the small core from a
  third slot of `fip.bin`. We leave that slot empty; the loader supports
  that, and then sets the core's start address, clears the mailbox
  message slots and leaves the core in reset. On `milkv_duo_256m_a53`
  U-Boot starts the core from the active firmware slot with `rtcore
  start` (see [design.md](design.md)).
- **Header on the second loader.** The loader and `fiptool.py` accept
  U-Boot only with a 32-byte header at the start of the image:

  | Offset | Size | Contents |
  | --- | --- | --- |
  | 0 | 4 | a jump over the header |
  | 4 | 4 | magic `BL33` (`0x33334c42`) |
  | 8 | 4 | checksum, filled in by `fiptool.py` |
  | 12 | 4 | size, filled in by `fiptool.py` |
  | 16 | 8 | run address (`CONFIG_TEXT_BASE`) |
  | 24 | 8 | reserved |

  Mainline U-Boot does not have it; our patch adds it under
  `CONFIG_SOPHGO_FSBL_HEADER`.
- **The boot ROM reads only the MBR.** A pure GPT card does not boot. The
  card has a hybrid MBR with one entry, for the boot partition.

### Replacing it on a running board

```sh
mount /dev/mmcblk0p1 /mnt
mv /mnt/fip.bin /mnt/fip.old
cp fip.bin /mnt/fip.bin
sync; umount /mnt
```

If the new one does not boot, the board stays down. Recovery is to put the
card in a PC and rename `fip.old` back; the partition is plain FAT.

## OpenSBI

Upstream 1.9, built for the `generic` platform. Before that we used
Sophgo's fork, which is version 0.9 from 2021.

- **Chip support is selected by device-tree names.** OpenSBI embeds
  U-Boot's device tree and enables its T-Head support for
  `sophgo,cv1800b`, `thead,c900-plic` and `thead,c900-clint`. Mainline
  U-Boot's tree has these names. The kernel has its own tree inside the
  FIT image, so the vendor kernel's different names do not matter.
- **`fence.tso`.** Compilers newer than Sophgo's emit this instruction for
  C++ atomics, and the C906 traps on it. Upstream OpenSBI emulates it
  (since 1.1); the 0.9 fork did not, so programs died with an illegal
  instruction. A test program running it 1000 times now exits normally.
- **Our patch** adds three vendor calls to the SBI base extension
  (functions 7, 8, 9) that hold, reset and release the small core. The
  vendor kernel uses them. They compile; they have not been exercised.
- **Not carried over:** Sophgo's system suspend. We do not use it.

## U-Boot

Mainline 2026.10, configured from mainline's `milkv_duo_defconfig` plus
the fragment `board/milkv_duo/u-boot/odin.config`; each board has its own
fragment and environment in `board/<board>/u-boot/`. Before that we used
Sophgo's 2021.10 tree (`odin-2021.10`).

The three patches for the Duo, on branch `odin-2026.10` of the fork (the
branch has more since: the Duo 256M pin table and the Cortex-A53 port;
the boards pin different commits of it):

1. **Image header** for the first-stage loader, described above.
2. **Pin functions.** The vendor kernel has no pinctrl driver and relies
   on the boot loader to set the pins. A table of the header's 25 pins is
   applied at start-up (`CONFIG_MILKV_DUO_PINMUX`); it gives the same
   state the vendor U-Boot left.
3. **SD writes.** With the mainline driver, reads worked and every write
   failed (`mmc write failed`), so the environment could not be saved and
   the attempt counter did not count. The PHY transmit-delay register
   (`0x04310240`) was left at its reset value of 0; the Linux driver sets
   `0x01000100`. Setting it at the U-Boot prompt made writes work, and
   clearing it broke them again.

What U-Boot does on each boot is the default environment in
`board/milkv_duo/u-boot/odin.env`:

1. Load the environment from the card. It is stored twice in partition 2,
   at 17 MiB and 17 MiB + 128 KiB.
2. Go through `BOOT_ORDER` and take the first slot with attempts left
   (`BOOT_A_LEFT`, `BOOT_B_LEFT`), taking one attempt from it.
3. Save the environment.
4. Read the FIT image from the slot's kernel partition and start it with
   the slot's root filesystem on the command line.
5. If that fails, reset. A slot that never comes up runs out of attempts,
   and the other one is tried.

The running system gives the attempt back when it marks the slot good.
The partition numbers in the script must match
`board/common/genimage.cfg`.

Without networking and EFI the binary is about 410 kB. `fip.bin` is about
515 kB in total.

## Not tested

- The small-core SBI calls.
- `reset` typed at the U-Boot prompt.
- Fallback to the other slot when one does not come up. Slot choice,
  the attempt counter and switching slots after an update work.
- The pins of the table one by one. The USB pins are right, since the USB
  network gadget works; on the Duo 256M so are the camera's, UART0,
  UART2 and SPI2.

## The SG2002 and its Cortex-A53

Built and booted on the Duo 256M:

- The SG2002 in RISC-V mode uses the same chain (board `milkv_duo_256m`).
- In ARM mode (board `milkv_duo_256m_a53`, header pin 35 tied to ground at
  power-on) the same loader source is built for the A53, and the monitor
  slot takes ARM Trusted Firmware in place of OpenSBI. Sophgo ships that
  as a binary, `plat/cv181x/prebuilt/bl31.bin` in the loader repository;
  we found no source for it. It sits at 0x80000000 and U-Boot at
  0x80200000, as in RISC-V mode.
- Mainline U-Boot had no ARM build for this chip. Our fork adds one:
  `ARCH_SOPHGO` with `arch/arm/mach-sophgo`, a device tree for the A53
  side and `milkv_duo_256m_a53_defconfig`. The drivers and the board file
  with the pin table are shared with the RISC-V build; reset goes through
  PSCI.
- `fip.bin` is built for one core: a card for one mode does not start in
  the other.

### Console on the Cortex-A53 board

U-Boot and Linux use UART2 on header pins 6 (TX) and 7 (RX), 115200
baud. UART0, the chip's usual console on pins 16 and 17, is left to the
control receiver: bytes arriving there would stop U-Boot's countdown, and
it is one of only two UARTs whose interrupt reaches the real-time core.
U-Boot sets the header's pin functions before its first output; Linux
sets its own through the pin controller.

The first-stage loader and ARM Trusted Firmware still print on UART0.
The loader's divisor is 25 MHz / (16 x 115200) rounded down to 13, so its
text comes out at 120192 baud, not 115200 (read in `uart_dw.c`; a device
that fixes its rate from the first bytes it hears ends up at 120192).
Moving or silencing that output is open.
