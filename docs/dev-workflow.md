# Development workflow and findings (Linux host, Dec 2026)

Notes from working on the pad from a Linux Mint 22.1 host (Ubuntu 24.04 base), without re-flashing the SD card.
The Windows/WSL workflow in `AGENTS.md` and `README.md` still applies for the full image build.

## Scripts

| Script | Purpose |
|---|---|
| `scripts/acm_run.py 'cmd'` | Run one command on the pad through its USB ACM shell and print the output. Picks the newest `/dev/ttyACM*`. |
| `scripts/acm_push.py file /remote/path` | Upload a file through the ACM shell: gzip + base64 in verified chunks (about 3 KB), resumes after a USB drop, checks the md5 at the end, then moves the file into place. A 400 KB binary takes about a minute. |
| `scripts/hidwatch.py [seconds]` | Print min/max/last of the X/Y bytes of the pad's HID reports (needs root for `/dev/hidraw*`: `sudo python3 scripts/hidwatch.py 8`). |
| `src/stickcal_test.c` | Host check for `src/stickcal.h`: `gcc -Wall -o /tmp/t src/stickcal_test.c && /tmp/t` prints `stickcal ok`. |

All three Python scripts need access to the serial port or hidraw node. The agent's sandbox hides `/dev` device nodes,
so run them unsandboxed (the user is in group `dialout`, so no sudo for the ACM port).

## Swapping `hidbridge` without re-flashing

1. `sudo apt install gcc-arm-linux-gnueabihf` (done on this host), then
   `arm-linux-gnueabihf-gcc -O2 -Wall -static -o out/hidbridge src/hidbridge.c && arm-linux-gnueabihf-strip out/hidbridge`.
2. `python3 scripts/acm_push.py out/hidbridge /usr/bin/hidbridge.new`.
3. `python3 scripts/acm_run.py "cp /usr/bin/hidbridge /root/hidbridge.old; mv /usr/bin/hidbridge.new /usr/bin/hidbridge; killall hidbridge"`
   (`init` respawns it; a running binary cannot be overwritten, so upload under another name and `mv`).

The backup `/root/hidbridge.old` on the pad is the build that was flashed in the image. Changes made this way are lost
on the next image flash, so also rebuild the image with `scripts/build-rootfs.sh`.

## Findings

### Hardware and device (confirmed on the unit)
- `/dev/tty1`: 60 columns x 20 rows. `fb0` is 320x480 at 32 bpp, so fbcon is rotated to landscape. Writing to
  `/dev/tty1` shows on the LCD, right way up (confirmed by eye). `consoleblank` is 0 (the screen never blanks).
- Backlight: `/sys/class/backlight/backlight`, `max_brightness` 1333, default 667.
- Power supplies: `axp20x-battery` (`capacity`, `status`), `axp20x-usb` (`online`, `input_current_limit` 500000, no
  `voltage_now`), `axp22x-ac`.
- UDC: `musb-hdrc.2.auto`. State reads `configured` while connected.
- The ACM shell is busybox `ash`: it restores the tty settings after every command line, so `stty -echo` must be on the
  same line as the command that reads (`stty -echo; cat > file; stty echo`). Characters are dropped without pacing
  (60 ms per 10 lines of 77 characters works); always verify with md5.
- `wc -c < missing_file` prints a shell error even with `2>/dev/null`; test with `[ -f file ]` first.
- No `$(...)`/backtick substitutions are possible in the agent's terminal tool; keep commands free of them.

### Open problem: the USB link re-enumerates on its own
- The pad drops off the host and reappears every few seconds to a few minutes, also while idle and independent of what
  we send. Host log: `usb 1-1: USB disconnect` followed by `new high-speed USB device` about 0.25 s later, no errors
  before it. The `ttyACM` number then increases (ACM0 -> ACM1 ...), so scripts must not hard-code it.
- Pad side during the drops: `configfs-gadget.pad gadget.0: End Point Request ERROR: -108` (ESHUTDOWN), no other
  USB message; the sampled UDC state stays `configured`, the uptime continues (no reboot) and the battery status does
  not change.
- Ruled out on the host: USB autosuspend (`power/control` = `on`). Not yet tested: another cable or port, stopping
  ModemManager (it is active and probes `ttyACM*`), disabling charging, `usb_core` debug messages, a build without the
  ACM function.
- It was not noticed in the earlier Windows tests, so the cause may be the host, the cable or the charge/VBUS path.
  Not caused by the Phase 1 changes (it started before the new `hidbridge` was installed).
- A controller that drops every minute is unusable, so this needs an answer before the menu work is worth much.

### Stick calibration (Phase 1)
- `src/stickcal.h` has the calibration load and the scaling; `src/hidbridge.c` applies it. Format of
  `/etc/s30/stick.cal`: `cx cy xmin xmax ymin ymax` (one line); defaults are upstream's measured ranges.
- Installed on the pad as a static ARM build; calibration file not written yet. Result on hardware: pending (see
  `plan.md`).
