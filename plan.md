# Plan: stick calibration, on-device menu, selectable device mode

Status: answers given (1 s hold, reboot for mode change, Switch available for testing). Details, scripts and
findings: `docs/dev-workflow.md`.

- Phase 0: DONE on hardware (Dec 2026). `/dev/tty1` is 60 columns x 20 rows (fb0 320x480 32 bpp, fbcon rotated to
  landscape); text shows on the LCD, right way up (confirmed); `consoleblank` = 0. Backlight
  `/sys/class/backlight/backlight`, max 1333. Battery `/sys/class/power_supply/axp20x-battery` (`capacity`, `status`).
  `build-rootfs.sh` compiles `src/hidbridge.c` with `arm-linux-gnueabihf-gcc -static`, so `padmenu.c` needs one more
  line there.
- Phase 1: code done (`src/stickcal.h`, `src/stickcal_test.c`, scaling in `src/hidbridge.c`); host test passes;
  cross-compiled and running on the pad (pushed with `scripts/acm_push.py`, md5 verified). Defaults active, no
  `stick.cal` written. PENDING: measure the calibrated axes (`sudo python3 scripts/hidwatch.py`, at rest and while
  sweeping), then write a measured `stick.cal` and compare.
- BLOCKER found: the pad's USB link re-enumerates every few seconds to minutes, also when idle (see
  `docs/dev-workflow.md`). Cause unknown; look at cable/port/ModemManager/charging before Phase 2.

## Decisions

- **Menu trigger:** Vol+ and Vol- held together for about 1 s. Both keys are on the second evdev device (gpio-keys),
  which `hidbridge` already opens as `vol`. If that device is missing, the combo is disabled.
- **UI:** a text menu on `/dev/tty1` through the framebuffer console. No libraries, no bitmap font.
- **Process split:** `hidbridge` keeps the evdev -> HID job. A new `padmenu` runs as a child process and reads the pad
  evdev on its own (evdev allows several readers).
- **Device switching:** the menu writes a mode file and reboots. Live gadget rebinding is out of scope.
- **Switch profile:** wired HORIPAD-style pad (0f0d:00c1), not a real Pro Controller.
- **Persistent state in `/etc/s30/`** (ext4 rootfs on the SD card):
  - `stick.cal`: one text line, `cx cy xmin xmax ymin ymax`.
  - `mode`: `pc` or `switch`.
  - A missing or invalid file falls back to defaults (upstream ranges: X 30-235, Y 47-218, centre ~0x8f/0x85).
  - Write with temp file, `rename`, `sync`.

## Phase 0: on-device checks (no flashing)

Use the ACM shell on COM7.

- Resolution of `/dev/fb0` and the text grid (`stty size` on tty1). Confirm `echo > /dev/tty1` shows on the LCD in a
  usable orientation.
- Paths: `/sys/class/backlight/*`, `/sys/class/power_supply/axp20x-*`.
- Check that `consoleblank` and kernel messages do not interfere; fix in `rootfs/etc/rc.pad` if they do.
- Read `scripts/build-rootfs.sh` to see how `hidbridge` is built, so `padmenu` is added the same way.

Exit: screen size and paths known; text seen on the LCD from the shell.

## Phase 1: stick calibration in `hidbridge`

- Load `/etc/s30/stick.cal` at start; defaults if missing or invalid.
- `scale(v, c, min, max, deadzone)`: scale each side of the centre separately (X is 113 below / 92 above centre),
  small deadzone, clamp to 0..255.
- Re-read the file when `padmenu` exits.
- Check: one assert-based test of `scale` as a small standalone C file run on the host (centre -> 0x80, min -> 0,
  max -> 255, bad range -> defaults).
- Hardware check: write `stick.cal` by hand over the ACM shell, watch the axes in `joy.cpl`.

Exit: the stick rests at centre and reaches both ends of the range.

## Phase 2: combo and menu plumbing with a stub menu

- `hidbridge`: poll with a timeout instead of `poll(-1)`.
- Both volume keys held for 1 s -> fork `padmenu`.
- While the child runs, send neutral reports (buttons 0, hat centred, sticks 0x80) and drop pad events.
- Unmute when the child exits, even if it crashed. Kill the child after a safety timeout so a hang cannot leave the
  host with a dead pad.
- Stub `padmenu`: clear tty1, print "menu", exit on B.
- Check: combo opens the stub; the host sees no buttons while it runs.

Exit: the stub opens and closes, the pad keeps working, the console is restored (cursor shown, screen cleared).

## Phase 3: the real `padmenu`

Navigation: d-pad up/down, A select, B back, 60 s without input leaves the menu.

1. **Calibrate stick.** Step 1: stick at rest, press A, average about 16 samples for the centre. Step 2: rotate fully,
   press A when done; the screen shows live raw X/Y and min/max so far. Reject a sweep that is too small (range under
   about 60). Save atomically.
2. **Brightness.** Left/right steps the backlight value.
3. **Battery.** Read-only: percentage and charging state.
4. **Device mode.** Placeholder until Phase 4.
5. **Reboot / Power off.**

Redraw only changed lines to avoid flicker.

Exit: a full calibrate, save and use cycle works without the ACM shell. The values shown in the wizard match
`joy.cpl` afterwards.

## Phase 4: device mode (PC / Switch)

- `hid-gadget` reads `/etc/s30/mode`:
  - `pc`: today's VID/PID and descriptor.
  - `switch`: 0f0d:00c1, HORIPAD-style descriptor, 8-byte report: 16 buttons, hat, LX, LY, RX, RY, vendor byte.
- `hidbridge` picks the report packer from the same file.
  - Switch hat is 0..7 with 8 = centred (different from the 0..8 encoding used today).
  - Mapping: L2/R2 -> ZL/ZR, Select/Start -> Minus/Plus, Vol+/Vol- -> Home/Capture; right stick stays centred.
- `padmenu` item "Device mode" writes the file and reboots.
- Check: `pc` behaves exactly as now (regression check in `joy.cpl`); `switch` needs a Switch.

Exit: a Switch accepts the pad in menus and games. Fallback if it rejects the descriptor: Pokken ID (0f0d:0092) with
its own descriptor.

## Phase 5: wrap-up

- Add `padmenu` to the rootfs build; touch `rootfs/etc/inittab` and defaults under `/etc/s30/` only if needed.
- Update `README.md`, `AGENTS.md` (known facts, TODO) and `docs/` with the file formats and recovery (delete
  `/etc/s30/*` over the ACM shell).
- Rebuild `out/s30pad.img`.

## Risks and fallbacks

| Risk | Mitigation |
|---|---|
| Wrong HORIPAD descriptor details | Compare against a known reference before testing; keep the `pc` profile untouched. |
| tty1 output unusable (orientation or size) | Phase 0 finds it early; fallback is mapping the framebuffer directly. |
| Menu crash leaves the pad muted | Parent unmutes on child exit and has a safety timeout. |
| Bad `stick.cal` | Validated on load, defaults on failure. |
| Vol keys leak to the host for 1 s | Accepted; they are only Home/Capture on the Switch profile. |
| No Switch to test | Mark the Switch profile untested in the docs. |

## Open questions

1. Is 1 s the right hold time for Vol+ and Vol-?
2. Is a reboot to change device mode acceptable?
3. Is a Switch (or dock) available to test Phase 4? If not, do Phases 0-3 and park Phase 4.
