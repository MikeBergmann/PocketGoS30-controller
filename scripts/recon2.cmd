@echo off
rem Second recon pass (read-only, except mounting debugfs in RAM which is gone after reboot).
rem Output goes to ..\dumps\. The stock adbd has no find/grep/dmesg/which/exec-out; flash dumps are in recon3.cmd.
set ADB=D:\Entwicklung\Android\SDK\platform-tools\adb.exe
set OUT=%~dp0..\dumps
if not exist "%OUT%" mkdir "%OUT%"

"%ADB%" shell "mount -t debugfs none /sys/kernel/debug; ls -la /sys/kernel/debug; cat /sys/kernel/debug/gpio" > "%OUT%\debugfs_gpio.txt" 2>&1
"%ADB%" shell "for g in 357 362; do echo gpio$g; cat /sys/class/gpio/gpio$g/direction /sys/class/gpio/gpio$g/value; done; ls -la /sys/class/gpio/gpiochip0 /sys/class/gpio/gpiochip1024" > "%OUT%\gpio_exported.txt" 2>&1
"%ADB%" shell "cat /etc/init.rc /etc/ts.conf /etc/ueventd.rc /etc/build.prop /etc/vold.fstab /init" > "%OUT%\etc_files.txt" 2>&1
"%ADB%" shell "ls -laR /etc/init.d /etc/rc.d /etc/modules.d /etc/modules-boot.d /lib/modules/3.4.39 /system" > "%OUT%\ls_etc_modules.txt" 2>&1
"%ADB%" shell "ls -la /tmp /tmp/rootfs /mnt /mnt/extsd /bin /sbin" > "%OUT%\ls_misc.txt" 2>&1
"%ADB%" shell "getevent -p" > "%OUT%\getevent_p.txt" 2>&1
echo done
