# PocketGo S30 as a USB game controller

Goal: make the PocketGo S30 (Miyoo-350 board, Allwinner A33 / sun8i, 512 MiB RAM) enumerate as a USB HID
gamepad on a PC, using a custom mainline Linux kernel booted from SD card. The stock firmware in SPI NOR
stays untouched.

## Known facts

- Stock firmware: Linux 3.4.39 (Allwinner BSP, "zkswe / Flythings"), vendor source not published.
  adb is enabled. The device shows on Windows as `USB\VID_1F3A&PID_1007`, serial `20080411`
  (MI_00 = MTP, MI_01 = ADB).
- Stock gadget is `android_usb` (mass storage, adb, mtp). No known HID function.
- SPI NOR (zb25q64, 8 MiB): `uboot` 0x0, `env` 0x60000, `boot` 0x80000, `res` 0x7a0000, `boot_logo` 0x7c0000.
- Stock log: `nbuttons=21`, `poll_interval=40`, `mcu_ts_*` (touch/MCU), failed i2c0 transfer to addr 0x60.
- Buttons: 21 direct GPIOs read by `gpio-keys-polled` (PB2-PB7, PG0-PG5, PG8-PG13, PL8, PL9, PL11). 16 are mapped to
  names (d-pad, A/B/X/Y, L/R/L2/R2, Select, Start, Vol+/-), all active-low. PB2-PB5 and PG5 never changed; MENU and
  stick click not found (MENU may be the AXP223 power key). Full table in `docs/buttons.md`.
- Analog stick: I2C MCU at i2c0 address 0x60 (`mcu_ts`, ABS_X/ABS_Y 0..255). Protocol (from bkacjios, not verified by us):
  a plain 4-byte read returns A, ~A, B, ~B; drop samples where the pairs do not add to 0xff. ABS_X = byte 2,
  ABS_Y = byte 0. Range X 30-235, Y 47-218, centre ~0x8f/0x85.
- SD card detect: stock labels PB0/PB1 as `cd`. The project DTS uses PB4, which is a button. bkacjios's notes say the
  real one is PB1 (active low).
- The S30's SD card currently runs Team Ruka's CFW (RetroArch + EmulationStation, https://github.com/Ruka-CFW/s30-cfw)
  on the stock kernel, mounted at `/mnt/extsd`. Do NOT overwrite that card; use a spare one.
- SPI flash dumped to `dumps/mtd/` (git-ignored, copy it somewhere safe). The `uboot` and `boot` images look
  encrypted (no strings), so no `script.bin`; the live GPIO table replaces it.
- Stock USB: `android_usb` functions `mtp,adb`, idVendor 1f3a, idProduct 1007. No HID. No `/proc/config.gz`.
- Only UART1 (`ttyS1`) is wired. Console needs the U-Boot/DTS changes already done in the project forks.
  The stock console is off (`console=` empty, `loglevel=0`) but the stock kernel already muxes UART1 to
  PG6 (TX) / PG7 (RX): `PG_CFG0 = 0x22000000`. Pads are unmarked; find PG6 with a scope using
  `scripts\uart_probe.cmd` (sends a 0x55 square wave through the stock `/dev/ttyS1`), no custom kernel needed.
- SD card boot takes priority over SPI, so booting a custom SD card is non-destructive.
- Docs: https://pocketgo-s30-cfw.github.io/ (sitemap: `/sitemap.xml`; the kernel page says `cd u-boot`, it means `cd linux`).

## Project forks (all last updated Nov/Dec 2021)

| Repo | Branch | Notes |
|---|---|---|
| https://github.com/PocketGo-S30-CFW/buildroot | `pocketgo-s30` | `make pocketgo_s30_defconfig` -> `output/images/sdcard.img`. Kernel config: `board/pocketgo/pocketgo-s30/linux.config`. NOTE: the defconfig sets `BR2_PACKAGE_ANDROID_TOOLS_ADBD=y` without the parent `BR2_PACKAGE_ANDROID_TOOLS=y`, so Kconfig drops it and the image has NO `adbd`; `S50adb` then fails. Fix before building. |
| https://github.com/PocketGo-S30-CFW/linux | `pocketgo-s30` | 5.16-rc. DTS: `arch/arm/boot/dts/sun8i-a33-pocketgo-s30.dts` |
| https://github.com/PocketGo-S30-CFW/u-boot | `pocketgo-s30` | defconfig `PocketGo_s30_a33` |

Already true in the project kernel: `USB_MUSB_SUNXI=y`, `USB_GADGET=y`, `USB_CONFIGFS=y`, `USB_CONFIGFS_F_FS=y`,
DTS `&usb_otg { dr_mode = "peripheral"; }`.
Missing: `USB_CONFIGFS_F_HID`, any GPIO/matrix keys, `INPUT_UINPUT`. DTS maps only 3 LRADC keys (Vol+, Vol-, Home).

Known risks:
- DTS is mostly copied from the Olimex A33; `mmc0` has `cd-gpios = PB4`, but PB4 is a BUTTON on the S30; real card detect is PB1 per bkacjios (stock labels PB0/PB1 `cd`; try `broken-cd;` as a fallback)
- The project's display does not work: its DTS has the wrong panel (`ilitek,ili9486`). The real one is an ILI9488 on MIPI-DSI,
  which works in the bkacjios fork (see above).
- Buildroot base is 2019.11 / GCC 10.3 and may not build on Ubuntu 24.04. Fallback: Ubuntu 20.04 WSL distro or container.

## Better base: bkacjios/pocketgo-s30-cfw (found later, NOT yet used)

https://github.com/bkacjios/pocketgo-s30-cfw, `NOTES.md` there has hardware notes and bring-up lessons. Mainline Linux
(pinned v7.3) and U-Boot (v2026.10) with Alpine userland, RetroArch and EmulationStation on top. Updated Nov 2026.
- Working there: display (ILI9488, MIPI-DSI 1 lane, not the ILI9486 of the project DTS), GPU (lima), buttons and the
  analog stick through ONE own input driver `pocketgo-s30-gamepad` (evdev gamepad), audio, USB serial shell + NCM
  network via configfs (`/etc/s30/rc`), UVC video, FEL boot (hold VOL- at power on), SPI flash boot.
- Its button map matches ours exactly (see `docs/buttons.md`); UART1 = PG6/PG7 at 115200 confirmed.
- Reusable for us: `linux/` (DTS, panel driver, gamepad driver), `patches/u-boot`, `build/kernel.config`
  (fragment on `sunxi_defconfig`), the configfs gadget script. We would add `USB_CONFIGFS_F_HID` and our own minimal
  rootfs (no RetroArch/EmulationStation/Mesa).
- LICENSE: the repo has NO top-level license file (404), but the kernel-side files we need carry GPL SPDX headers
  (checked): the gamepad driver `GPL-2.0-only`, the panel driver `GPL-2.0`, the DTS `GPL-2.0+ OR MIT`, plus
  `MODULE_LICENSE("GPL")`. Those three can be reused under the GPL with the headers kept (and source offered if we
  ship an image). Everything else (`build.sh`, rootfs overlay, launcher, `utils/`, `tools/`) has no license that we
  found: use it only as a local clone, do not copy it into this repo. U-Boot patches are probably GPL (unchecked).
- Gotcha from their DTS: no `usb0_vbus_power-supply` on `&usbphy`; with it the PHY saw no VBUS and the gadget never
  attached.
- Needs kernel 6.15+ APIs (panel driver), so it cannot go onto the 5.16 Buildroot kernel.

## Environment

- Since Dec 2026 work is also done from a Linux Mint 22.1 host (`/home/mike/work/PocketGoS30-controller`) with the pad on USB
  (`/dev/ttyACM*` = ACM shell). Scripts `scripts/acm_run.py`, `acm_push.py`, `hidwatch.py` and the findings (display
  60x20 on tty1, USB link drops, quirks of the busybox shell) are in `docs/dev-workflow.md`. Planned work (stick
  calibration, Vol+/Vol- menu, PC/Switch device mode): `plan.md`. The agent terminal needs to run unsandboxed to see
  `/dev/ttyACM*` and `/dev/hidraw*`; no sudo is available to it.

- Windows host, WSL2 `Ubuntu-24.04` (12 cores, 16 GB RAM, plenty of disk). Build ONLY on the WSL ext4 filesystem
  (e.g. `~/pocketgo`), never under `/mnt/d`.
- This repo holds notes, scripts, DTS/config patches and recon dumps. The big clones live in WSL, not here.
- `adb` is already installed (Android SDK platform-tools 37.0.1) at `D:\Entwicklung\Android\SDK\platform-tools\adb.exe`,
  not on PATH. Call it by full path. The S30 shows up as `20080411  device`.
- Running `adb` from the agent terminal needs it to be unsandboxed.
- Stock adbd quirks: no `exec-out`; no `find`, `grep`, `dmesg`, `which` on the device; MTD nodes are under
  `/dev/mtd/mtdNro`; debugfs must be mounted first (`mount -t debugfs none /sys/kernel/debug`). Device scripts
  must have LF line endings (CRLF breaks them). Use `kill -STOP/-CONT` on `emulationstation`, never `kill`.
  The device rebooted twice during early capture attempts (cause not found).
- `scripts/recon*.cmd` dump the stock firmware to `dumps/`; `scripts/guided_capture.py` maps buttons to GPIOs.

## Install

Windows:
- [x] Android platform-tools (`adb`): already in `D:\Entwicklung\Android\SDK\platform-tools`
- [ ] SD card writer for `sdcard.img` (Rufus, balenaEtcher or Win32DiskImager)
- [ ] 3.3 V USB-UART adapter + terminal (PuTTY / Tera Term), 115200 8N1, on UART1
- [ ] A spare SD card (stock firmware also uses the card slot; keep the original card untouched)

WSL (Ubuntu 24.04):
- [x] `sudo apt update && sudo apt install -y build-essential git wget unzip rsync bc cpio file patch perl python3 python3-dev python3-setuptools swig flex bison libssl-dev libncurses-dev libelf-dev libgnutls28-dev libyaml-dev device-tree-compiler u-boot-tools gcc-arm-linux-gnueabihf` (done, plus `libusb-1.0-0-dev pkg-config` for sunxi-tools; can be run as `wsl -d Ubuntu-24.04 -u root`, no password needed)
- [ ] Optional, only for FEL boot: `sunxi-tools` plus `usbipd-win` on Windows to pass USB into WSL. SD boot is simpler, skip unless needed.

## Clone (in WSL)

```
mkdir -p ~/pocketgo && cd ~/pocketgo
git clone -b pocketgo-s30 https://github.com/PocketGo-S30-CFW/buildroot.git
# Only if building outside Buildroot (Buildroot fetches these itself):
git clone -b pocketgo-s30 https://github.com/PocketGo-S30-CFW/linux.git
git clone -b pocketgo-s30 https://github.com/PocketGo-S30-CFW/u-boot.git
```

The Linux clone is a full kernel tree (large). Prefer `--depth 1` if you only need the branch tip.

Done: Buildroot, Linux and U-Boot are cloned shallow (`--depth 1`) into `/home/mikeb/pocketgo/{buildroot,linux,u-boot}` (WSL)
by `scripts/build.sh`. Buildroot builds the kernel and U-Boot from these local trees (`local.mk` with
`LINUX_OVERRIDE_SRCDIR`/`UBOOT_OVERRIDE_SRCDIR`), which avoids downloading the full kernel history. Edit the DTS in
`~/pocketgo/linux/arch/arm/boot/dts/sun8i-a33-pocketgo-s30.dts`.

Board files in the clone: `board/pocketgo/pocketgo-s30/` (`linux.config`, `boot.cmd`, `genimage.cfg`, `post-build.sh`,
`rootfs_overlay/etc/init.d/S50adb`, `patches/linux/0001-linux-reverse-dtc-changes.patch`).
`S50adb` already builds a configfs gadget (VID 1d6b / PID 0104, adb via FunctionFS) and binds it to UDC
`musb-hdrc.1.auto`; add the HID function to this same script. Untested. If it works, adb over USB gives a shell
without UART.

## Build

`wsl -d Ubuntu-24.04 -- bash /mnt/d/Entwicklung/PocketGoS30-controller/scripts/build.sh` (clones, configures, builds; safe to
re-run, `make` resumes). Output: `~/pocketgo/buildroot/output/images/sdcard.img` (61 MB, also copy to the repo folder,
git-ignored). Full log `~/pocketgo/build.log`; on failure read `~/pocketgo/build.fail.txt` (about 40 lines), not the log.
The config fragment `config/buildroot.fragment` re-adds `adbd`.

Gotchas hit (all handled in the script):
- Buildroot refuses a PATH with spaces (WSL adds the Windows PATH): the script sets a clean PATH.
- Buildroot does not apply `BR2_GLOBAL_PATCH_DIR` patches to an `*_OVERRIDE_SRCDIR` tree: the script applies
  `board/.../patches/linux/*.patch` to `~/pocketgo/linux` (needed, else the DTB step wants libyaml/dt_binding_check).
  After changing the source tree by hand with a patch, `rm -rf output/build/linux-custom` (stale rsync copy).
- Built OK on Ubuntu 24.04 with GCC 13 as host; no need for the 20.04 fallback.

## TODO

### 0. Decide the base
- [x] Decision: use mainline kernel + U-Boot, built by `scripts/build-s30.sh` from release tarballs (URL/sha256 in
  `config/upstream.env`) plus the board files vendored in `board/` (from bkacjios commit 0e2e1e4f, see `NOTICE`); no
  clone of the other repo is needed. Kernel options: `config/kernel.fragment` (incl. `USB_CONFIGFS_F_HID`); `boot.cmd`
  in `board/u-boot/` mounts `/dev/mmcblk0p1`. Rebuilt this way Dec 2026 (builds OK; not yet booted on hardware).
- [x] `scripts/build-s30.sh` written and run OK (Linux 7.3.4 + `USB_CONFIGFS_F_HID=y`, U-Boot 2026.10). Output in
  `~/pocketgo/s30-build/` (`boot/zImage`, `boot/sun8i-a33-pocketgo-s30.dtb`, `boot/boot.scr`,
  `u-boot-sunxi-with-spl.bin`, `MANIFEST.txt` with sha256; manifest copy in `out/`, git-ignored). Log
  `~/pocketgo/build-s30.log`, failure summary `~/pocketgo/build-s30.fail.txt`.
- [x] `scripts/build-rootfs.sh` builds `out/s30pad.img` (256 MB, git-ignored; also `~/pocketgo/s30-build/s30pad.img`):
  U-Boot at 8 KiB + one ext4 partition (Alpine minirootfs + `rootfs/` overlay + `/boot`). Built OK, NOT yet booted.
  Overlay: `etc/inittab`, `etc/rc.pad`, `usr/libexec/hid-gadget` (configfs gadget `pad`: HID + ACM, VID 1d6b/PID 0104,
  5-byte report: 16 buttons, hat, X, Y). `src/hidbridge.c` (static ARM binary, evdev "PocketGo S30 Gamepad" ->
  `/dev/hidg0`). Shells on ttyS0 and on USB ACM (ttyGS0). Button bits: B,A,X,Y,L1,R1,L2,R2,Select,Start,ThumbL = 0..10,
  Vol+ = 11, Vol- = 12 (second evdev device, found by KEY_VOLUMEUP).
- [x] Booted on hardware (Dec 2026) and CONFIRMED WORKING: Windows shows the gamepad in `joy.cpl`, buttons, d-pad, stick
  and volume keys work. Stick click and MENU do not exist on this unit's inputs (see below).
- [x] Booted on hardware: kernel boots, Windows shows HID gamepad + COM7 (ACM shell, 115200). dmesg shows
  i2c NACKs from 0x60 every ~5.4 s (also in upstream NOTES, harmless); hidden from the LCD via `printk` level 1 in `rc.pad`.
  Stick click (PG5 `thumbl`) does not change at all in `/sys/kernel/debug/gpio` when pressed (verified); MENU not found.
  Workflow without re-flashing: the ACM shell on COM7 (PowerShell `IO.Ports.SerialPort`); uploading a binary as base64
  needs pauses (60 ms per 10 lines) or characters are dropped; check md5sum.
- [ ] Open: stick click / MENU (maybe not wired); no battery/idle-power handling.
- [ ] Open: the USB link re-enumerates every few seconds to minutes on the Linux host (cause unknown, see
  `docs/dev-workflow.md`).
- [ ] In progress: stick calibration (`src/stickcal.h`, installed on the pad, measurement pending), menu, device mode: `plan.md`.
- Token hygiene: never fetch whole upstream files; use head/grep/sed ranges and `head_lines`/`tail_lines`.

### 1. Recon on the stock firmware (no flashing)
- [x] Install platform-tools, confirm `adb devices` lists the S30 (Windows shows driver "Zkswe")
- [x] `adb shell cat /proc/bus/input/devices`; `getevent -p` done
- [x] `adb shell cat /sys/kernel/debug/gpio` done (21 button GPIOs, see `docs/buttons.md`). No `/proc/config.gz`.
- [x] `android_usb` functions are `mtp,adb`, no HID function
- [x] `script.bin`/`sys_config.fex` not on the device filesystem; the SPI boot images look encrypted. Not needed, GPIO table is enough.
- [x] Run the button capture (`python scripts/guided_capture.py`), 16 buttons mapped in `docs/buttons.md` (MENU / stick click not found)
- [ ] Find the I2C MCU (0x60) stick protocol (needs `i2cdump` on a mainline image, or a tiny static ARM tool on stock)
- [x] Record the button -> GPIO/ADC/i2c mapping in `docs/buttons.md` (GPIOs done, button names pending)
- [x] Backup: SPI NOR partitions dumped to `dumps/mtd/` (git-ignored; copy them somewhere safe)

### 2. Get a working serial console (SUPERSEDED, optional)
Not needed anymore: the USB ACM shell (COM7 on Windows, `ttyGS0`) gives a root shell. Only wire UART1 if boot fails before
the gadget starts. Notes kept for that case:
- [ ] Find the UART1 TX pad (PG6) with the scope: `scripts\uart_probe.cmd 300` (0x55 square wave). RX = PG7. Note pads in `docs/uart.md`.
- [ ] 3.3 V adapter only (TX->S30 RX, RX->S30 TX, GND; never VCC, never 5 V). IO rail probably 3.0 V (inferred, not measured);
  ~1 kOhm in series in the adapter TX line.

### 3. Boot the project's image unchanged (SKIPPED)
Replaced by the bkacjios kernel/U-Boot (section 0). The old Buildroot build (`scripts/build.sh`, 5.16 kernel) still
works but is no longer used.

### 4. USB gadget enumerates as HID (DONE)
- [x] `USB_CONFIGFS_F_HID=y` via `config/kernel.fragment`
- [x] configfs gadget script `rootfs/usr/libexec/hid-gadget` (HID gamepad + ACM)
- [x] Windows shows the gamepad in `joy.cpl`; the gadget works with upstream DTS (no `usb0_vbus_power-supply`)

### 5. Real buttons (DONE)
- [x] Buttons and stick come from upstream's `pocketgo-s30-gamepad` driver (no DTS work needed on our side)
- [x] `src/hidbridge.c` evdev -> `/dev/hidg0`, autostarted by `rootfs/etc/inittab`; all working in `joy.cpl`
  except stick click / MENU (no signal on this unit)

### 6. Polish (optional)
- [ ] Idle power: backlight off, CPU frequency, battery state
- [ ] Stick click / MENU (PG5 shows no change; maybe unwired; MENU maybe the AXP223 power key)
- [ ] Stick calibration/deadzone (raw 0..255 range is X 30-235, Y 47-218 per upstream notes)
- [x] Write up the working recipe in `README.md`
