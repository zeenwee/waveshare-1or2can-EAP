@echo off
REM ============================================================
REM  T2CAN-WS2CH 单 CAN 固件 —— 刷机脚本（分区刷，只写 app0）
REM
REM  用法：双击运行，或 FLASH-SingleCAN.bat COM3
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
set FW=%HERE%firmware\T2CAN-ws2ch-v3.30.3-ws2ch.11-singlcan-zh.app.bin
set BACKUP=%HERE%backup-%PORT%

REM esptool 依次尝试：包内 tools → 微雪安装包 → PATH
set ESPTOOL=
if exist "%HERE%tools\esptool.exe" set ESPTOOL=%HERE%tools\esptool.exe
if not defined ESPTOOL if exist "E:\tesla-fsd\微雪双can刷机固件及教学\install_waveshare\tools\esptool.exe" set ESPTOOL=E:\tesla-fsd\微雪双can刷机固件及教学\install_waveshare\tools\esptool.exe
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
echo   串口 %PORT%
echo   固件 %~nxFW%
echo   esptool %ESPTOOL%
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
echo [4/4] 完成。
echo.
echo   接线：只接 X179 13/14 到板子 CAN_1 的 H/L，CAN_2 悬空。
echo   单 CAN 模式默认已开启（CAN A 缺席）。
echo   面板：设置 - 接线 - 单 CAN 模式，可开关（切换需重启）。
echo.
echo   回退：把 firmware\ROLLBACK-original-v3.30.3.app.bin 写到 0x10000 即可。
echo.
pause
endlocal
