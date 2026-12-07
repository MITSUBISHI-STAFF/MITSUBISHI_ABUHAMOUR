@echo off
setlocal
set "VBS=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\FleetMaster Sales Sync.vbs"
if exist "%VBS%" del /f /q "%VBS%" >nul 2>&1
schtasks /Query /TN "FleetMaster Sales Sync" >nul 2>&1
if not errorlevel 1 schtasks /Delete /TN "FleetMaster Sales Sync" /F >nul 2>&1
echo Automatic Outlook sync has been removed (startup and Task Scheduler).
echo If a hidden sync is still running, sign out of Windows and sign in again.
pause
