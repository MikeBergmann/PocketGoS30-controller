# PocketGo S30 as a USB game controller

[![CI](https://github.com/MikeBergmann/PocketGoS30-controller/actions/workflows/ci.yml/badge.svg)](https://github.com/MikeBergmann/PocketGoS30-controller/actions/workflows/ci.yml)

Makes the PocketGo S30 handheld (Miyoo-350 board, Allwinner A33) show up as a USB HID gamepad on a PC. It boots a
custom mainline Linux kernel from an SD card and exposes a HID gadget on the USB device port, fed by the handheld's
buttons and analog stick. The stock firmware in SPI flash stays untouched; remove the SD card to get it back.

**Status: working.** On Windows the S30 appears as a gamepad in `joy.cpl` (d-pad as hat, A/B/X/Y, L1/R1/L2/R2,
Select, Start, Vol+/Vol-, analog stick) plus a serial shell (COM port). Not working: stick click and MENU (no signal
on this unit).

Notes and task list: [`AGENTS.md`](AGENTS.md). Button/GPIO table: [`docs/buttons.md`](docs/buttons.md).

## How it works

- **Kernel and U-Boot** (Linux 7.3.4, U-Boot 2026.10) are downloaded as release tarballs (URL and sha256 in
  `config/upstream.env`) and combined with the board files in `board/`: DTS, the `pocketgo-s30-gamepad` and ILI9488
  panel drivers, U-Boot patches and defconfig. Kernel options are in `config/kernel.fragment`. No other repository is
  needed.
- **Rootfs**: Alpine minirootfs plus `rootfs/`. `usr/libexec/hid-gadget` creates a configfs gadget (HID gamepad + ACM
  serial). `src/hidbridge.c` turns evdev events into 5-byte HID reports on `/dev/hidg0`.
- **HID report**: 16 buttons (B, A, X, Y, L1, R1, L2, R2, Select, Start, ThumbL, Vol+, Vol-, bits 0..12), hat, X, Y (0..255).

## Download the image

**Releases (permanent):** download `s30pad.img.xz` from the
[Releases page](../../releases), extract it (7-Zip, or `xz -d`) to get `s30pad.img`, then write it as described under
[Use](#use). Releases are created by pushing a tag, e.g. `git tag v1.0 && git push origin v1.0`.

**CI artifacts (temporary):** every CI run also builds the image. To get it without building:

1. Open the repository's **Actions** tab and pick the latest successful **CI** run on `main`.
2. Under **Artifacts** download `s30pad-img` (you need to be logged in to GitHub).
3. GitHub delivers it as a `.zip`; unzip it to get `s30pad.img` (and `MANIFEST.txt`), then write the image as
   described under [Use](#use). With the GitHub CLI: `gh run download -n s30pad-img`.

Artifacts expire after 90 days (the GitHub default); re-run the workflow or build locally if it is gone.

## Build

The build runs on Linux (Ubuntu 24.04 tested) and needs about 10 GB of disk and 10-20 minutes. The two scripts take
all paths from their own location, so the repo can be anywhere. Work files go to `~/pocketgo/`.

### Ubuntu (native)

```bash
sudo apt update && sudo apt install -y build-essential git curl wget rsync bc cpio file patch perl \
  python3 python3-dev python3-setuptools swig flex bison libssl-dev libncurses-dev libelf-dev \
  libgnutls28-dev libyaml-dev device-tree-compiler u-boot-tools gcc-arm-linux-gnueabihf \
  fakeroot e2fsprogs fdisk xz-utils

git clone https://github.com/MikeBergmann/PocketGoS30-controller.git
cd PocketGoS30-controller
bash scripts/build-s30.sh       # kernel + U-Boot
bash scripts/build-rootfs.sh    # out/s30pad.img (256 MB)
```

### Windows with WSL2

1. Install an Ubuntu 24.04 distro: `wsl --install -d Ubuntu-24.04`.
2. Install the packages from the Ubuntu section above inside that distro (`sudo apt ...`).
3. Clone the repo **on the WSL ext4 filesystem** (for example `~/PocketGoS30-controller`), not under `/mnt/c` or
   `/mnt/d`: builds there are very slow and break on case-insensitive paths.
   ```bash
   git clone https://github.com/MikeBergmann/PocketGoS30-controller.git ~/PocketGoS30-controller
   cd ~/PocketGoS30-controller
   bash scripts/build-s30.sh
   bash scripts/build-rootfs.sh
   ```
   Running it from the Windows side also works, if the repo is on a Windows drive:
   `wsl -d Ubuntu-24.04 -- bash /mnt/d/<path>/scripts/build-s30.sh` (the sources are still unpacked and built in
   `~/pocketgo` inside WSL).
4. The image is at `out/s30pad.img` in the repo; from Windows open it via `\\wsl$\Ubuntu-24.04\home\<user>\PocketGoS30-controller\out`.

### Build output and problems

- `out/s30pad.img`: SD card image (U-Boot at 8 KiB + one ext4 partition). `out/MANIFEST.txt`: versions and sha256 of
  the kernel and U-Boot outputs.
- Logs: `~/pocketgo/build-s30.log`. On failure read the short summary `~/pocketgo/build-s30.fail.txt` or
  `~/pocketgo/build-rootfs.fail.txt`.
- Both scripts are safe to re-run. `scripts/build.sh` (old Buildroot / 5.16 kernel) is superseded and kept for
  reference only.

## Use

1. Write `out/s30pad.img` to a **spare** SD card (Rufus, balenaEtcher, Win32DiskImager, or `dd` on Linux). Do not use
   the card that holds your other firmware: it gets overwritten.
2. Put the card in the S30, power on, connect USB to the PC. The SD card boots before the SPI flash.
3. The PC shows a gamepad (Windows: `joy.cpl`) and a serial port (115200) with a root shell.

The stick MCU logs an i2c error every ~5 s (harmless, known upstream); the LCD console is silenced with `printk`
level 1.

## AI assisted

This project is developed with the help of an AI coding assistant. The AI reads and analyses the device over adb,
writes the notes and scripts, and proposes changes. Hardware work and decisions are done by me. Check the notes and
scripts before relying on them, especially anything that writes to the device.

## License

GPL-2.0-only, see [`LICENSE`](LICENSE). Third-party files in `board/` keep their own headers, see [`NOTICE`](NOTICE).

## Credits

`board/` contains GPL-licensed kernel and U-Boot files taken from
[bkacjios/pocketgo-s30-cfw](https://github.com/bkacjios/pocketgo-s30-cfw) (see [`NOTICE`](NOTICE)). Thanks also to the
[PocketGo-S30-CFW](https://github.com/PocketGo-S30-CFW) project and its documentation at
https://pocketgo-s30-cfw.github.io/. No firmware dumps or other third-party files are included here.
