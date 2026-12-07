FLEET MASTER - OUTLOOK SALES SYNC (Windows)
===========================================

WHAT IT DOES
------------
This small Windows tool reads the daily Sales Revenue Excel attachment from
Microsoft Outlook and uploads it to Fleet Master. The Daily Sales tab then
imports it automatically and calculates each day's sales increase.

No Azure app registration is needed and your email password is never used.
It reads Outlook through your existing Windows Outlook profile.

REQUIREMENTS
------------
- Windows PC with CLASSIC Outlook desktop installed and signed in.
  Important: "New Outlook" (the new web-style Outlook) does not support this.
  If needed, turn off "Try the new Outlook" and use classic Outlook.
- A Fleet Master SUPERVISOR account (not a mechanic account).
- Internet connection.
- The PC must stay logged on and Outlook should stay open.
- Run setup as the same Windows user who uses Outlook. Do not use
  "Run as administrator", or the saved password cannot be read later.

FILES
-----
  Setup-Sales-Sync.bat       first-time setup + email test + auto-sync
  Outlook-Sales-Sync.ps1     the sync tool
  Enable-Auto-Sync.bat       turn on automatic sync at login
  Disable-Auto-Sync.bat      turn off automatic sync
  Diagnose-Sales-Sync.bat    print a full diagnosis for support

SETUP (ONE TIME)
----------------
1. Copy ALL of the files above to a permanent folder, for example:
     C:\FleetMaster
   Do not run them from a Downloads or Temp folder.

2. Double-click Setup-Sales-Sync.bat.
   - Enter a Fleet Master supervisor username (e.g. SAKAREEM).
   - Enter that supervisor's Fleet Master password.
     The password is encrypted for this Windows user only.
   - The setup lists recent Outlook emails with Excel attachments so you can
     confirm the daily email is found.
   - Choose Y to turn on automatic sync every 30 minutes.

3. Open Fleet Master -> Daily Sales tab. It will sync automatically.
   You can also press "Sync Outlook" there at any time.

AUTOMATIC SYNC
--------------
Automatic sync uses the Windows Startup folder (no administrator rights).

  Enable-Auto-Sync.bat     starts it now and at every Windows login
  Disable-Auto-Sync.bat    stops it starting at the next login

The hidden sync checks every 30 minutes while you are logged on. Keep Outlook
open. If a copy is already running, a second copy closes itself.

If you prefer Task Scheduler instead, run:
  powershell -ExecutionPolicy Bypass -File Outlook-Sales-Sync.ps1 -InstallTask
But if that task never runs on this PC, use Enable-Auto-Sync.bat instead.

IF THE EMAIL IS NOT FOUND
-------------------------
Open Outlook-Sales-Sync.ps1 in Notepad and adjust these lines near the top:

  $FolderPath             = "Inbox"
  $SubjectContains        = ""
  $AttachmentNameContains = "Sales Revenue"

- If the daily email is moved to a subfolder, set FolderPath, for example:
    "Inbox\Sales Reports"
- To match a subject, set SubjectContains, for example:
    "Daily Cash Report"
- To match a different attachment name, change AttachmentNameContains.

Then run Diagnose-Sales-Sync.bat to test.

MANUAL / TEST RUNS
------------------
Open PowerShell in this folder and run:

  powershell -ExecutionPolicy Bypass -File Outlook-Sales-Sync.ps1 -List
  powershell -ExecutionPolicy Bypass -File Outlook-Sales-Sync.ps1
  powershell -ExecutionPolicy Bypass -File Outlook-Sales-Sync.ps1 -Force
  powershell -ExecutionPolicy Bypass -File Outlook-Sales-Sync.ps1 -Watch

-List    shows recent matching emails without uploading.
(no switch) runs one sync now.
-Force   re-uploads matching emails even if already sent.
-Watch   stays running and syncs every 30 minutes (used by auto-sync).

LOG
---
The tool writes a log to:

  %LOCALAPPDATA%\FleetMaster\sales-sync.log

Check it if an upload fails. The log is rotated when it reaches 2 MB.

SECURITY
--------
- Your Outlook/email password is never requested or stored.
- The Fleet Master supervisor password is encrypted with Windows DPAPI for the
  current Windows user.
- The upload uses the public Fleet Master key and your supervisor login.
- Sales files go to the private Important Docs storage under sales/ and are
  readable only by Fleet Master supervisors.
- The Important Docs page does not show the sales/ folder.

TROUBLESHOOTING
---------------
Run Diagnose-Sales-Sync.bat first. It tests Outlook, the saved login, a manual
upload and prints the latest log lines.

- "New Outlook": classic Outlook is required. The script cannot read the new
  Outlook app. Switch back to classic Outlook.
- "No Fleet Master login saved": run Setup-Sales-Sync.bat.
- "Fleet Master login failed": check the supervisor username/password.
- "No matching email found": adjust FolderPath / SubjectContains /
  AttachmentNameContains in Outlook-Sales-Sync.ps1, then run -List.
- Automatic sync does not run:
    * Run Enable-Auto-Sync.bat (recommended, no admin needed).
    * Keep the PC logged on and Outlook open.
    * Check the log file for "Automatic sync started" and "Sync finished".
    * If the old Task Scheduler task exists but never runs, disable it and use
      Enable-Auto-Sync.bat instead.
- Upload failed (401/403): the account is not a supervisor.
- Outlook shows "A program is trying to access e-mail address information":
  click Allow. Keep Outlook open so the background sync can read the inbox.
- Upgrading from an older copy: replace all files with the new ZIP, then run
  Enable-Auto-Sync.bat once. It removes the old Task Scheduler entry.
- After moving the files to a new folder, run Enable-Auto-Sync.bat again so the
  startup shortcut points to the new location.
