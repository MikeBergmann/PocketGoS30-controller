# PocketGo S30 as a USB game controller

Goal: make the PocketGo S30 handheld (Miyoo-350 board, Allwinner A33) show up as a USB HID gamepad on a PC.
The plan is to boot a custom mainline Linux kernel from an SD card, expose a HID gadget over the USB
device port, and feed it the handheld's buttons and analog stick. The stock firmware in SPI flash stays untouched.

**Status: working.** Booted from an SD card, the S30 shows up on Windows as a USB HID gamepad (`joy.cpl`) with the
d-pad (hat), A/B/X/Y, L1/R1/L2/R2, Select, Start, Vol+/Vol- and the analog stick, plus a serial shell (COM port).
Not working: stick click and MENU (no signal on this unit). The SPI flash stays untouched; remove the SD card to get the
stock firmware back.

The task list and all technical notes are in [`AGENTS.md`](AGENTS.md). Button/GPIO details: [`docs/buttons.md`](docs/buttons.md).

## How it works

- Kernel (Linux 7.3) and U-Boot (2026.10) are built from the pinned
  [bkacjios/pocketgo-s30-cfw](https://github.com/bkacjios/pocketgo-s30-cfw) clone (`config/upstream.env`). Its
  `pocketgo-s30-gamepad` driver reads the 15 GPIO buttons and the I2C stick MCU as one evdev device. We add
  `USB_CONFIGFS_F_HID` (`config/kernel-extra.fragment`).
- Rootfs: Alpine minirootfs plus `rootfs/`. `usr/libexec/hid-gadget` creates a configfs gadget (HID gamepad + ACM serial).
  `src/hidbridge.c` turns evdev events into 5-byte HID reports on `/dev/hidg0`.
- HID report: 16 buttons (B, A, X, Y, L1, R1, L2, R2, Select, Start, ThumbL, Vol+, Vol-, bit 0..12), hat, X, Y (0..255).

## Build and use

Needs WSL2 Ubuntu 24.04 with the build packages from `AGENTS.md`. Build on the WSL ext4 filesystem, not under `/mnt/d`.

```
wsl -d Ubuntu-24.04 -- bash /mnt/d/Entwicklung/PocketGoS30-controller/scripts/build-s30.sh     # kernel + U-Boot, ~10 min
wsl -d Ubuntu-24.04 -- bash /mnt/d/Entwicklung/PocketGoS30-controller/scripts/build-rootfs.sh  # out/s30pad.img (256 MB)
```

Write `out/s30pad.img` to a **spare** SD card (Rufus, balenaEtcher or Win32DiskImager), put it in the S30, power on, connect
USB. Failure summaries: `~/pocketgo/build-s30.fail.txt`, `~/pocketgo/build-rootfs.fail.txt`.

Debugging: the root shell is on the new COM port (115200). The stick MCU logs an i2c error every ~5 s (harmless, known
upstream); the LCD console is silenced with `printk` level 1.

`scripts/build.sh` (old Buildroot / 5.16 kernel) is superseded and kept only for reference.
## AI assisted

This project is developed with the help of an AI coding assistant (the Zed agent). The AI reads and
analyses the device over adb, writes the notes and scripts, and proposes changes. Hardware work and decisions are
done by me. Check the notes and scripts before relying on them, especially anything that writes to the device.

## Credits

Builds on [bkacjios/pocketgo-s30-cfw](https://github.com/bkacjios/pocketgo-s30-cfw) (mainline kernel, U-Boot and the
gamepad driver; used as a local clone, nothing copied into this repo) and the
[PocketGo-S30-CFW](https://github.com/PocketGo-S30-CFW) project
and its documentation at https://pocketgo-s30-cfw.github.io/. No firmware dumps or third-party files are included here.
