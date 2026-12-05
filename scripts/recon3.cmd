@echo off
rem Third pass: dump SPI NOR partitions via /tmp (RAM) and read button-related config from the SD card.
set ADB=D:\Entwicklung\Android\SDK\platform-tools\adb.exe
set OUT=%~dp0..\dumps
if not exist "%OUT%\mtd" mkdir "%OUT%\mtd"
if not exist "%OUT%\sd" mkdir "%OUT%\sd"

"%ADB%" shell "cat /dev/mtd/mtd0ro > /tmp/mtd0.bin; cat /dev/mtd/mtd1ro > /tmp/mtd1.bin; cat /dev/mtd/mtd2ro > /tmp/mtd2.bin; cat /dev/mtd/mtd3ro > /tmp/mtd3.bin; cat /dev/mtd/mtd4ro > /tmp/mtd4.bin; ls -la /tmp/*.bin"
"%ADB%" pull /tmp/mtd0.bin "%OUT%\mtd\mtd0_uboot.bin"
"%ADB%" pull /tmp/mtd1.bin "%OUT%\mtd\mtd1_env.bin"
"%ADB%" pull /tmp/mtd2.bin "%OUT%\mtd\mtd2_boot.bin"
"%ADB%" pull /tmp/mtd3.bin "%OUT%\mtd\mtd3_res.bin"
"%ADB%" pull /tmp/mtd4.bin "%OUT%\mtd\mtd4_boot_logo.bin"
"%ADB%" shell "rm /tmp/mtd0.bin /tmp/mtd1.bin /tmp/mtd2.bin /tmp/mtd3.bin /tmp/mtd4.bin"

"%ADB%" shell "ls -laR /mnt/extsd/PGOS30-Doc /mnt/extsd/.config /mnt/extsd/bin /mnt/extsd/share" > "%OUT%\sd_ls.txt" 2>&1
"%ADB%" shell "ls -la /mnt/extsd/retroarch /mnt/extsd/retroarch/autoconfig /mnt/extsd/retroarch/autoconfig/udev" > "%OUT%\sd_ls_retroarch.txt" 2>&1
"%ADB%" pull /mnt/extsd/README "%OUT%\sd\README"
"%ADB%" pull /mnt/extsd/PGOS30-Doc "%OUT%\sd\PGOS30-Doc"
"%ADB%" pull /mnt/extsd/.config "%OUT%\sd\config"
echo done
