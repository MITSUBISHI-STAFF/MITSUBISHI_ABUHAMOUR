FLEET MASTER - OUTLOOK SALES SYNC (Windows)
===========================================

WHAT IT DOES
------------
This small Windows tool reads the daily Sales Revenue Excel attachment from
Microsoft Outlook and uploads it to Fleet Master. The new Daily Sales tab then
imports it automatically and calculates each day's sales increase.

No Azure app registration is needed and your email password is never used.
It reads Outlook through your existing Windows Outlook profile.

REQUIREMENTS
------------
- Windows PC with Outlook desktop installed and signed in.
- A Fleet Master SUPERVISOR account (not a mechanic account).
- Internet connection.
- The PC must be logged on when the scheduled task runs (Outlook can be open).

SETUP (ONE TIME)
----------------
1. Copy the folder containing:
     Outlook-Sales-Sync.ps1
     Setup-Sales-Sync.bat
     README - Outlook Sales Sync.txt
   to C:\FleetMaster (or any permanent folder).

2. Double-click Setup-Sales-Sync.bat.
   - Enter a Fleet Master supervisor username (e.g. SAKAREEM).
   - Enter that supervisor's Fleet Master password.
     The password is encrypted for this Windows user only.
   - The setup then lists recent Outlook emails with Excel attachments so you
     can confirm the daily email is found.
   - Choose Y to install the automatic task every 30 minutes.

3. Open Fleet Master -> Daily Sales tab. It will sync automatically.
   You can also press "Sync Outlook" there at any time.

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

Then double-click Setup-Sales-Sync.bat again (or run:
  powershell -ExecutionPolicy Bypass -File Outlook-Sales-Sync.ps1 -List
) to test.

MANUAL / TEST RUNS
------------------
Open PowerShell in this folder and run:

  powershell -ExecutionPolicy Bypass -File Outlook-Sales-Sync.ps1 -List
  powershell -ExecutionPolicy Bypass -File Outlook-Sales-Sync.ps1
  powershell -ExecutionPolicy Bypass -File Outlook-Sales-Sync.ps1 -Force

-List    shows recent matching emails without uploading.
(no switch) runs one sync now.
-Force   re-uploads matching emails even if already sent.

SCHEDULE
--------
The setup can install "FleetMaster Sales Sync" in Task Scheduler. It runs every
30 minutes while you are logged on. To change it, open Task Scheduler and edit
that task, or run:

  powershell -ExecutionPolicy Bypass -File Outlook-Sales-Sync.ps1 -InstallTask

LOG
---
The tool writes a log to:

  %LOCALAPPDATA%\FleetMaster\sales-sync.log

Check it if an upload fails.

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
- "No Fleet Master login saved": run Setup-Sales-Sync.bat.
- "Fleet Master login failed": check the supervisor username/password.
- "No matching email found": adjust FolderPath / SubjectContains /
  AttachmentNameContains in Outlook-Sales-Sync.ps1, then run -List.
- Task does not run: the PC must be logged on. Check Task Scheduler ->
  FleetMaster Sales Sync. Outlook may also need to be open.
- Upload failed (401/403): the account is not a supervisor.
