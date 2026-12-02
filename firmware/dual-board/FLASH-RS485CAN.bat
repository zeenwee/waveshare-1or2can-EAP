@echo off
REM ============================================================
REM  T2CAN 三路CAN双板固件 —— 板 2 刷机脚本
REM  目标板: Waveshare ESP32-S3-RS485-CAN (单 CAN, 只有 TWAI)
REM
REM  用法: 双击运行，或 FLASH-RS485CAN.bat COM3
REM
REM  1. 备份 NVS(0x9000) 与 otadata(0xE000) 到 backup-COMx\
REM  2. 读回本板自己的分区表(0x8000) 并校验 —— 不通过就停，不要烧
REM  3. 把 app.bin 写进 app0 分区 (0x10000)
REM  4. 回读校验
REM
REM  不写 bootloader / partitions / boot_app0：
REM  板 2 的分区表可能与板 1 不同，所以只写应用分区，保留板上原有布局。
REM ============================================================
setlocal
set PORT=%1
if "%PORT%"=="" set PORT=COM3

set HERE=%~dp0
set FW=%HERE%firmware\T2CAN-v3.30.3-ws2ch.12-wsrs485-zh.app.bin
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
echo   板 2: Waveshare ESP32-S3-RS485-CAN
echo   串口 %PORT%
echo   固件 %~nxFW%
echo ============================================================
echo.
echo [1/5] 备份 NVS + otadata 到 %BACKUP%
mkdir "%BACKUP%" 2>nul
"%ESPTOOL%" --port %PORT% --before usb-reset --after no-reset --baud 460800 read-flash 0x9000 0x5000 "%BACKUP%\nvs.bin"
"%ESPTOOL%" --port %PORT% --before usb-reset --after no-reset --baud 460800 read-flash 0xE000 0x2000 "%BACKUP%\otadata.bin"

echo.
echo [2/5] 读回本板分区表 @0x8000
"%ESPTOOL%" --port %PORT% --before usb-reset --after no-reset --baud 460800 read-flash 0x8000 0x1000 "%BACKUP%\partitions-read.bin"

echo.
echo [3/5] 校验分区表（app0 必须在 0x10000 且 >= 1.82 MB）
set CHECK=SKIP
where python >nul 2>nul && set CHECK=PY
if "%CHECK%"=="PY" (
  python "%HERE%tools\verify-partition.py" "%BACKUP%\partitions-read.bin"
  if errorlevel 1 (
    echo.
    echo [ABORT] 分区表校验未通过 —— 不要继续烧录。
    echo         本板 app0 的起始地址或大小与本包假设不符。
    pause
    exit /b 1
  )
) else (
  echo [WARN] 没找到 python，无法自动校验分区表。
  echo        请手动确认上面读回的分区表里 app0 的起始地址是 0x10000。
  echo        不确定就按任意键停在这里，然后按 Ctrl+C 退出。
  pause
)

echo.
echo [4/5] 写入 app0 @ 0x10000
"%ESPTOOL%" --port %PORT% --before usb-reset --after hard-reset --baud 460800 write-flash --flash_mode dio --flash_freq 80m --flash_size 16MB 0x10000 "%FW%"

echo.
echo [5/5] 回读校验
"%ESPTOOL%" --port %PORT% --before usb-reset --after no-reset --baud 460800 verify-flash 0x10000 "%FW%"

echo.
echo ============================================================
echo   板 2 刷机完成
echo.
echo   接线: X179 的 2/3 (Party) 接板子 CAN 端子的 H/L。
echo          板 2 只有一路 CAN，没有 CAN A，也没有 MCP2515。
echo   面板: 设置 - 接线 - 拓扑，选 "Party only"。
echo          板 2 的"单 CAN 模式"开关不可用（本板没有 CAN A）。
echo.
echo   回退: 把 firmware\ROLLBACK-original-v3.30.3.app.bin 写到 0x10000。
echo ============================================================
echo.
pause
endlocal
