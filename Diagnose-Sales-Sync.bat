@echo off
setlocal
cd /d "%~dp0"
title Fleet Master - Outlook Sync Diagnosis
echo ============================================================
echo   Fleet Master - Outlook Sales Sync diagnosis
echo ============================================================
echo.
echo Windows user : %USERNAME%
echo Folder        : %~dp0
echo.
echo --- Saved login -------------------------------------------------
if exist "%LOCALAPPDATA%\FleetMaster\sales-sync.json" (
  echo Found: %LOCALAPPDATA%\FleetMaster\sales-sync.json
) else (
  echo MISSING: no saved login. Run Setup-Sales-Sync.bat first.
)
echo.
echo --- Outlook search test ----------------------------------------
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Outlook-Sales-Sync.ps1" -List
echo.
echo --- One manual sync now ----------------------------------------
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Outlook-Sales-Sync.ps1"
echo.
echo --- Last log lines ---------------------------------------------
if exist "%LOCALAPPDATA%\FleetMaster\sales-sync.log" (
  powershell -NoProfile -Command "Get-Content '$env:LOCALAPPDATA\FleetMaster\sales-sync.log' -Tail 25"
) else (
  echo No log file yet.
)
echo.
echo --- Automatic sync ---------------------------------------------
if exist "%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\FleetMaster Sales Sync.vbs" (
  echo Startup auto-sync is INSTALLED.
) else (
  echo Startup auto-sync is NOT installed. Run Enable-Auto-Sync.bat.
)
echo.
echo Copy the text above and send it to support if the sync still fails.
pause
