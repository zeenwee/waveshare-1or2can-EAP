@echo off
REM ============================================================
REM  T2CAN 三路CAN双板固件 —— 板 1 刷机脚本
REM  目标板: Waveshare ESP32-S3-CAN-2CH (双 CAN)
REM
REM  用法: 双击运行，或 FLASH-WS2CH.bat COM3
REM
REM  1. 备份 NVS(0x9000) 与 otadata(0xE000) 到 backup-COMx\
REM  2. 把 app.bin 写进 app0 分区 (0x10000)
REM  3. 回读校验
REM
REM  不写 bootloader / partitions / boot_app0 —— 板上已有内容与本包一致，
REM  NVS 区保持不动（危险区开关 / 车型 / 拓扑全部保留）。
REM ============================================================
setlocal
set PORT=%1
if "%PORT%"=="" set PORT=COM3

set HERE=%~dp0
set FW=%HERE%firmware\T2CAN-v3.30.3-ws2ch.12-ws2ch-zh.app.bin
set BACKUP=%HERE%backup-%PORT%
set ESPTOOL=
if exist "%HERE%tools\esptool.exe" set ESPTOOL=%HERE%tools\esptool.exe
if not defined ESPTOOL for %%I in (esptool.exe) do if not "%%~$PATH:I"=="" set ESPTOOL=%%~$PATH:I

if not exist "%FW%" (
  echo [ERROR] 找不到固件: %FW%
  pause
  exit /b 1
)
if not defined ESPTOOL (
  echo [ERROR] 找不到 esptool.exe
  pause
  exit /b 1
)

echo ============================================================
echo   板 1: Waveshare ESP32-S3-CAN-2CH (双 CAN)
echo   串口 %PORT%
echo   固件 %~nxFW%
echo ============================================================
echo.
echo [1/4] 备份 NVS + otadata 到 %BACKUP%
mkdir "%BACKUP%" 2>nul
"%ESPTOOL%" --port %PORT% --before usb-reset --after no-reset --baud 460800 read-flash 0x9000 0x5000 "%BACKUP%\nvs.bin"
"%ESPTOOL%" --port %PORT% --before usb-reset --after no-reset --baud 460800 read-flash 0xE000 0x2000 "%BACKUP%\otadata.bin"

echo.
echo [2/4] 写入 app0 @ 0x10000
"%ESPTOOL%" --port %PORT% --before usb-reset --after hard-reset --baud 460800 write-flash --flash_mode dio --flash_freq 80m --flash_size 16MB 0x10000 "%FW%"

echo.
echo [3/4] 回读校验
"%ESPTOOL%" --port %PORT% --before usb-reset --after no-reset --baud 460800 verify-flash 0x10000 "%FW%"

echo.
echo [4/4] 完成
echo.
echo   接线（三路 CAN 方案）:
echo     CAN_1 (TWAI, GPIO 15/16)  -> X179 13/14 (Chassis)
echo     CAN_2 (XL2515, SPI)      -> X179 9/10  (Body)
echo     板 2 (RS485-CAN)         -> X179 2/3   (Party)
echo.
echo   面板: 设置 - 接线 - 拓扑，选 "Body + Chassis"（或 "Party + Chassis"）。
echo         刷完固件后"单 CAN 模式"开关可关（需要重启），即恢复双 CAN。
echo.
echo   回退:
echo     firmware\ROLLBACK-singlcan-v3.30.3-ws2ch.12-en.app.bin  (上一版单 CAN 包)
echo     firmware\ROLLBACK-original-v3.30.3.app.bin                (原始官方固件)
echo.
pause
endlocal
