@echo off
setlocal
cd /d "%~dp0"
title Fleet Master - Outlook Sales Sync Setup
echo ============================================================
echo   Fleet Master - Outlook Sales Sync
echo ============================================================
echo.
echo This connects your Outlook inbox to the Fleet Master Daily Sales tab.
echo No Azure app and no email password are needed.
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Outlook-Sales-Sync.ps1" -Setup
if errorlevel 1 goto end
echo.
echo Checking Outlook for the daily Sales Revenue attachment...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Outlook-Sales-Sync.ps1" -List
echo.
set /p INSTALL=Install the automatic task (every 30 minutes)? (Y/N):
if /I "%INSTALL%"=="Y" powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Outlook-Sales-Sync.ps1" -InstallTask
echo.
echo If the task was installed, keep Outlook open and this PC logged on.
echo You can run this file again at any time to test or change the login.
:end
echo.
pause
