# PocketGo S30 inputs (from stock firmware recon)

Source: `scripts/recon*.cmd` output in `dumps/` (git-ignored). Stock kernel 3.4.39, `gpio-keys-polled`
driver ("Zkswe POLLED Keys", `nbuttons=21`, `poll_interval=40` ms).

## Input devices

| event | name | what |
|---|---|---|
| event0 | `gpio-keys-polled` | 21 buttons, keycodes `0x3a`..`0x4e` (58..78), direct GPIOs |
| event1 | `mcu_ts` | analog stick(s) via I2C MCU, `/devices/platform/twi.0/i2c-0/0-0060`, ABS_X/ABS_Y 0..255 (rest ~128, fuzz 1) |
| event3 | `axp22-supplyer` | power key (KEY_POWER 0x74) on the AXP223 PMIC |
| event5 | `sndcodec Linein Jack` | headphone jack switch |
| event6 | `headset` | headset keys / volume (0x72, 0x73, 0xd3, 0xe2) |

Keycode bitmap `KEY=7fff fc000000 0` decodes to codes 58..78 (CAPSLOCK, F1..F10, NUMLOCK, SCROLLLOCK,
KP7 KP8 KP9 KPMINUS KP4 KP5 KP6 KPPLUS): placeholder codes, the real names come from the capture below.

## The 21 button GPIOs (stock `/sys/kernel/debug/gpio`, all inputs)

sunxi numbering: pin = bank*32 + n (PA=0, PB=32, ..., PG=192, PL=352).

| gpio | pin | | gpio | pin |
|---|---|---|---|---|
| 34 | PB2 | | 200 | PG8 |
| 35 | PB3 | | 201 | PG9 |
| 36 | PB4 | | 202 | PG10 |
| 37 | PB5 | | 203 | PG11 |
| 38 | PB6 | | 204 | PG12 |
| 39 | PB7 | | 205 | PG13 |
| 192 | PG0 | | 360 | PL8 |
| 193 | PG1 | | 361 | PL9 |
| 194 | PG2 | | 363 | PL11 |
| 195 | PG3 | | | |
| 196 | PG4 | | | |
| 197 | PG5 | | | |

Note: PB2-PB5 read low at rest, the other 17 high.

## Other pins seen

| gpio | pin | label |
|---|---|---|
| 32, 33 | PB0, PB1 | `cd` (card detect) |
| 122 | PD26 | unknown, in, high |
| 233 | PH9 | unknown, out, high |
| 357 | PL5 | `SUNXI_Linein_detect` |
| 358 | PL6 | unknown, out, low |
| 362 | PL10 | exported via sysfs by userspace, out, low |

## Consequences for the mainline DTS (`sun8i-a33-pocketgo-s30.dts`)

- `mmc0` has `cd-gpios = <&pio 1 4 ...>` (PB4). PB4 is a BUTTON on the S30. The real card detect is probably
  PB0 (or PB1). Fix: `cd-gpios = <&pio 1 0 GPIO_ACTIVE_LOW>` (verify) or `broken-cd;`.
- Add a `gpio-keys` node for the 16 mapped buttons (`GPIO_ACTIVE_LOW`, pull-ups probably external, add
  `bias-pull-up` via pinctrl if they float). Suggested codes: BTN_DPAD_*, BTN_SOUTH/EAST/WEST/NORTH, BTN_TL/TR/TL2/TR2,
  BTN_SELECT, BTN_START, KEY_VOLUMEUP/DOWN.
- The MCU at I2C0 address 0x60 needs a driver or a userspace reader on `/dev/i2c-0`. Protocol UNKNOWN.
  Plan: on the mainline image run `i2cdetect -y 0` / `i2cdump -y 0 0x60`, move the stick, find the bytes.

## Button map (captured with `scripts/guided_capture.py`)

All mapped buttons are active-low (pin idles high, goes low when pressed). Keycodes were not captured (not needed,
mainline assigns its own `linux,code`).

| button | gpio | pin |
|---|---|---|
| UP | 201 | PG9 |
| DOWN | 200 | PG8 |
| LEFT | 360 | PL8 |
| RIGHT | 361 | PL9 |
| A | 204 | PG12 |
| B | 202 | PG10 |
| X | 205 | PG13 |
| Y | 203 | PG11 |
| L | 38 | PB6 |
| R | 195 | PG3 |
| L2 | 39 | PB7 |
| R2 | 194 | PG2 |
| SELECT | 363 | PL11 |
| START | 196 | PG4 |
| VOLUME UP | 193 | PG1 |
| VOLUME DOWN | 192 | PG0 |

Not found: MENU and stick click (no GPIO changed). MENU may be the PMIC power key (event3, KEY_POWER, AXP223),
not a GPIO.

Unassigned pins that never changed: PB2, PB3, PB4, PB5 (all LOW at rest, so not plain active-low buttons;
maybe unused or active-high) and PG5 (high at rest). Probably unused slots of the 21-entry table.

## Other facts

## Cross-check with bkacjios/pocketgo-s30-cfw (their notes, NOT verified by us)

- Their button map matches ours for all 16 buttons. They call L/R `L1`/`R1`. PG5 is probably the stick click (dead on
  their unit, matches our "PG5 never changed"). PB2-PB5 are stock `gpkey18-21`: read as pressed at rest, match no button,
  left out of their DTS (same as our "low at rest").
- Stick MCU (I2C0 0x60, SDA/SCL on PH2/PH3): a 4-byte read returns `A, ~A, B, ~B`; drop samples where a pair does not add
  to 0xff. ABS_X = byte 2 (right = high), ABS_Y = byte 0 (up = low). Range X 30-235, Y 47-218, centre ~0x8f/0x85, noise +-1.
  Occasional I2C errors every ~5.6 s are harmless there.
- SD card detect: mmc0 on PF0-PF5, card detect PB1 (active low), not PB0 or PB4.
- Other pins: LCD reset PD26 (ours: PD26 unknown in/high), speaker amp enable PH9 (ours: PH9 out/high), headphone detect
  PL5 (low = plugged), blue LED PL10 (active low), backlight PWM0 on PH0, USB OTG ID PL7, SPI0 flash on PC0-PC3.
- Display: ILI9488 320x480, MIPI-DSI 1 lane, video mode, RGB888, reset PD26, power AXP dc1sw + dldo1 3.3 V.

## Other facts

- The stock SD card runs Team Ruka's CFW (RetroArch, EmulationStation) on the stock kernel. Its RetroArch
  "s30" input driver exposes 14 buttons (B Y Select Start Up Down Left Right A X L R L2 R2) plus one stick
  (left X = axis 1, left Y = axis 0).
- SPI flash boot images (`dumps/mtd/mtd0_uboot.bin`, `mtd2_boot.bin`) look encrypted/obfuscated: no strings,
  so `script.bin` can not be read from them. The live GPIO table above replaces it.
- Stock USB: `android_usb` functions are `mtp,adb`, idVendor 1f3a, idProduct 1007. No HID function. No `/proc/config.gz`.

## HID report mapping (working, Dec 2026)

Done by `src/hidbridge.c`: button bits 0..12 = B (BTN_SOUTH), A, X, Y, L1, R1, L2, R2, Select, Start, ThumbL, Vol+, Vol-; d-pad -> hat switch; stick -> X/Y (0..255). ThumbL (PG5) and MENU produce no signal on this unit (PG5 verified unchanged in `/sys/kernel/debug/gpio`).
