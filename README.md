# PocketGo S30 as a USB game controller

Goal: make the PocketGo S30 handheld (Miyoo-350 board, Allwinner A33) show up as a USB HID gamepad on a PC.
The plan is to boot a custom mainline Linux kernel from an SD card, expose a HID gadget over the USB
device port, and feed it the handheld's buttons and analog stick. The stock firmware in SPI flash stays untouched.

**Status:** early research. The stock firmware has been analysed and 16 buttons are mapped to GPIO pins
(see [`docs/buttons.md`](docs/buttons.md)). Nothing is built or booted yet. The analog stick (an I2C MCU)
is not decoded yet. Next: find the UART pads, build and boot the community Buildroot image, enable the USB HID gadget.

The task list and all technical notes are in [`AGENTS.md`](AGENTS.md).

## AI assisted

This project is developed with the help of an AI coding assistant (the Zed agent). The AI reads and
analyses the device over adb, writes the notes and scripts, and proposes changes. Hardware work and decisions are
done by me. Check the notes and scripts before relying on them, especially anything that writes to the device.

## Credits

Builds on the [PocketGo-S30-CFW](https://github.com/PocketGo-S30-CFW) project (U-Boot, Linux and Buildroot forks)
and its documentation at https://pocketgo-s30-cfw.github.io/. No firmware dumps or third-party files are included here.
