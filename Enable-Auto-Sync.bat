@echo off
setlocal
cd /d "%~dp0"
set "PS1=%~dp0Outlook-Sales-Sync.ps1"
set "STARTUP=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup"
set "VBS=%STARTUP%\FleetMaster Sales Sync.vbs"

if not exist "%PS1%" (
  echo Could not find Outlook-Sales-Sync.ps1 next to this file.
  echo Keep all the Fleet Master Sales Sync files in the same folder.
  if /I not "%~1"=="/quiet" pause
  exit /b 1
)
if not exist "%STARTUP%" mkdir "%STARTUP%" >nul 2>&1

> "%VBS%" echo Set sh = CreateObject("WScript.Shell")
>>"%VBS%" echo sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""%PS1%"" -Watch", 0, False

echo.
echo Automatic Outlook sync is ON.
echo It starts now and every 30 minutes while this Windows user is logged on.
echo Startup file: "%VBS%"
echo.
echo Log file: %LOCALAPPDATA%\FleetMaster\sales-sync.log
echo Keep Outlook open on this PC.

schtasks /Query /TN "FleetMaster Sales Sync" >nul 2>&1
if not errorlevel 1 (
  schtasks /Delete /TN "FleetMaster Sales Sync" /F >nul 2>&1
  echo Old Task Scheduler entry removed to avoid a double sync.
)

start "" wscript.exe "%VBS%"
if /I not "%~1"=="/quiet" pause
exit /b 0
