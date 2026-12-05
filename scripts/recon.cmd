@echo off
rem Read-only recon of the stock S30 firmware over adb. Output goes to ..\dumps\
set ADB=D:\Entwicklung\Android\SDK\platform-tools\adb.exe
set OUT=%~dp0..\dumps
if not exist "%OUT%" mkdir "%OUT%"

"%ADB%" shell cat /proc/bus/input/devices > "%OUT%\input_devices.txt" 2>&1
"%ADB%" shell cat /proc/mtd > "%OUT%\mtd.txt" 2>&1
"%ADB%" shell cat /proc/mounts > "%OUT%\mounts.txt" 2>&1
"%ADB%" shell cat /proc/cmdline > "%OUT%\cmdline.txt" 2>&1
"%ADB%" shell cat /proc/version > "%OUT%\version.txt" 2>&1
"%ADB%" shell cat /proc/interrupts > "%OUT%\interrupts.txt" 2>&1
"%ADB%" shell ls -la /proc/config.gz > "%OUT%\config_gz_ls.txt" 2>&1
"%ADB%" shell ls -la /sys/class/android_usb/android0 > "%OUT%\android_usb_ls.txt" 2>&1
"%ADB%" shell "for f in functions iManufacturer idVendor idProduct bDeviceClass; do echo $f: ; cat /sys/class/android_usb/android0/$f; done" > "%OUT%\android_usb_values.txt" 2>&1
"%ADB%" shell "ls -la / /system /etc /res /userdata /data /usr /lib/modules" > "%OUT%\ls_roots.txt" 2>&1
"%ADB%" shell "ls -la /sys/kernel/debug" > "%OUT%\debugfs_ls.txt" 2>&1
"%ADB%" shell "ls /sys/class/gpio /sys/class/input /sys/class/leds /sys/class/pwm 2>&1" > "%OUT%\sysfs_ls.txt" 2>&1
"%ADB%" shell "ls -la /dev/input /dev/i2c-* /dev/spidev* /dev/mtd* 2>&1" > "%OUT%\dev_ls.txt" 2>&1
"%ADB%" shell "lsmod" > "%OUT%\lsmod.txt" 2>&1
"%ADB%" shell "ps" > "%OUT%\ps.txt" 2>&1
echo done
