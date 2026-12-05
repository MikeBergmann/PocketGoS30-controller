@echo off
rem Make the stock kernel transmit a 0x55 pattern on UART1 (PG6 = TX) for N seconds (default 120), to find the pad with a scope.
rem Usage: scripts\uart_probe.cmd [seconds]
set ADB=D:\Entwicklung\Android\SDK\platform-tools\adb.exe
set SECS=%1
if "%SECS%"=="" set SECS=120
"%ADB%" push "%~dp0uart_probe.sh" /tmp/uart_probe.sh
"%ADB%" shell "sh /tmp/uart_probe.sh %SECS%"
