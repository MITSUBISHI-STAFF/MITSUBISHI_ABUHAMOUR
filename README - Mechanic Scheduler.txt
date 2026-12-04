MECHANIC SCHEDULER — HOME COPY
==============================

Files in this folder
--------------------
1. Mechanic Scheduler.html
   The full app. Double-click it to open in Chrome or Microsoft Edge.

2. Scheduler data.json
   The current shared scheduler data (mechanics, shifts, leaves, temporary
   shifts, lube rotation and timesheet jobs).

How to open it at home
----------------------
1. Keep both files in the same folder.
2. Open "Mechanic Scheduler.html" in Chrome or Edge.
3. The app saves your work automatically in that browser on that computer.

Connecting the shared data at home
----------------------------------
The JSON file is the shared source of truth. Browser storage is only local.

1. Open the app and go to the Team sync panel.
2. Press "Join with an existing file..." and choose "Scheduler data.json".
3. After you make changes, the app writes them back to that JSON file.
4. If you copy the folder to another computer, join the JSON file again there.

Important notes
---------------
- Browser storage is per computer and per browser. The JSON file is what keeps
  the team on the same data.
- Do not rename the HTML file if you want to keep the same browser storage.
- The app needs Chrome or Edge for the shared-file feature.
- Use the Print button to print the monthly schedule first, then the timesheet.

Timesheet quick guide
---------------------
- The Timesheet is the second tab, after the monthly schedule.
- Date, mechanic and shift come from the schedule automatically.
- Group leader defaults by shift:
    Early / Morning / Mid = SHIFAD
    Evening = ZIAD
  You can still type a different leader for one mechanic.
- Actual hours are calculated automatically after Time in and Time out are
  entered (minus the break).
- Flat rate / service time is entered manually.
- Quality testers have an "Include" checkbox. Uncheck it when that tester is
  not working in the timesheet that day. Excluded testers stay visible as a
  compact row but are left out of the totals and the printout.
- Every job line prints, and empty cells stay blank on paper.

Files prepared from:
C:\Users\ZALMALOUF\OneDrive - Nasser bin Khaled (NBK)\Documents\Default Project
