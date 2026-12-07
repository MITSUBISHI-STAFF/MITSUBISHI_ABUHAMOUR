<#
  Fleet Master - Outlook Sales Sync
  ---------------------------------
  Reads the daily Sales Revenue Excel attachment from the Outlook Inbox and
  uploads it to the Fleet Master storage folder (important-docs/sales/).
  Fleet Master's Daily Sales tab then imports it automatically.

  No Azure app and no email password are needed: Outlook is read through the
  existing Windows Outlook profile. The Fleet Master supervisor password is
  stored encrypted for this Windows user (DPAPI).

  Usage:
    Setup-Sales-Sync.bat          first-time setup + test + optional schedule
    Outlook-Sales-Sync.ps1        run one sync now
    Outlook-Sales-Sync.ps1 -List  show recent matching emails
    Outlook-Sales-Sync.ps1 -Setup change the Fleet Master login
    Outlook-Sales-Sync.ps1 -InstallTask  schedule every 30 minutes
    Outlook-Sales-Sync.ps1 -Force re-upload matching emails already sent
    Outlook-Sales-Sync.ps1 -Watch keep running and sync every 30 minutes

  If the daily email is in a subfolder or the attachment has another name,
  edit $FolderPath, $SubjectContains and $AttachmentNameContains below.
#>

param(
  [switch]$Setup,
  [switch]$List,
  [switch]$InstallTask,
  [switch]$Force,
  [switch]$Watch,
  [int]$IntervalMinutes = 30
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
try { Add-Type -AssemblyName System.Net.Http | Out-Null } catch {}

# ---- Fleet Master connection (publishable key is safe in the page) ----------
$SupabaseUrl  = "https://biqghqmmwdaqfhwzeboq.supabase.co"
$SupabaseKey  = "sb_publishable_LcONs4l64LTX8bGtwjzvVA_nG65Z09x"
$Bucket       = "important-docs"
$SalesPrefix  = "sales"

# ---- Outlook search settings -----------------------------------------------
# Folder path under the default Inbox. Examples: "Inbox" or "Inbox\Sales Reports"
$FolderPath            = "Inbox"
# Leave blank to accept any subject. Example: "Daily Cash Report"
$SubjectContains       = ""
# Attachment file name must contain this text (case-insensitive).
$AttachmentNameContains = "Sales Revenue"
$MaxMessages           = 400     # newest messages to scan per run
$MaxUploads            = 25      # safety limit per run

# ---- Local state -------------------------------------------------------------
$AppDir     = Join-Path $env:LOCALAPPDATA "FleetMaster"
$ConfigPath = Join-Path $AppDir "sales-sync.json"
$LogPath    = Join-Path $AppDir "sales-sync.log"

function Write-Log([string]$message) {
  $line = "{0}  {1}" -f (Get-Date).ToString("yyyy-MM-dd HH:mm:ss"), $message
  Write-Host $line
  try {
    if (!(Test-Path $AppDir)) { New-Item -ItemType Directory -Path $AppDir -Force | Out-Null }
    Add-Content -Path $LogPath -Value $line -Encoding UTF8
  } catch { }
}

function Load-Config {
  if (Test-Path $ConfigPath) {
    try { return (Get-Content $ConfigPath -Raw | ConvertFrom-Json) } catch { }
  }
  return $null
}

function Save-Config($cfg) {
  if (!(Test-Path $AppDir)) { New-Item -ItemType Directory -Path $AppDir -Force | Out-Null }
  $cfg | ConvertTo-Json -Depth 6 | Set-Content -Path $ConfigPath -Encoding UTF8
}

function Get-PlainPassword([string]$encrypted) {
  $secure = ConvertTo-SecureString $encrypted
  $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
  try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}

function Username-To-Email([string]$name) {
  $slug = ($name.Trim().ToLower() -replace '[^a-z0-9]+', '.').Trim('.')
  return "$slug@abuh.local"
}

function Test-Contains([string]$text, [string]$needle) {
  if ([string]::IsNullOrWhiteSpace($needle)) { return $true }
  return ($text -like "*$needle*")
}

function Get-OutlookFolder {
  $outlook = New-Object -ComObject Outlook.Application
  $namespace = $outlook.GetNamespace("MAPI")
  $folder = $namespace.GetDefaultFolder(6)   # olFolderInbox
  if ($FolderPath -and $FolderPath -ne "Inbox") {
    $parts = $FolderPath -split "\\"
    if ($parts.Length -gt 0 -and $parts[0] -eq "Inbox") {
      if ($parts.Length -le 1) { $parts = @() } else { $parts = $parts[1..($parts.Length - 1)] }
    }
    foreach ($part in $parts) { $folder = $folder.Folders.Item($part) }
  }
  return @{ Outlook = $outlook; Namespace = $namespace; Folder = $folder }
}

function Find-MatchingAttachment($message) {
  $extensions = @(".xlsx", ".xls")
  foreach ($attachment in $message.Attachments) {
    $name = [string]$attachment.FileName
    $ext = [IO.Path]::GetExtension($name).ToLower()
    if ($extensions -contains $ext -and (Test-Contains $name $AttachmentNameContains)) {
      return $attachment
    }
  }
  return $null
}

function Do-Setup {
  Write-Host ""
  Write-Host "Fleet Master - Outlook Sales Sync setup" -ForegroundColor Cyan
  Write-Host "Use a Fleet Master SUPERVISOR account (not a mechanic account)."
  Write-Host "The password is encrypted for this Windows user only."
  Write-Host ""
  $username = Read-Host "Fleet Master username (e.g. SAKAREEM)"
  if ([string]::IsNullOrWhiteSpace($username)) { throw "No username entered." }
  $secure = Read-Host "Fleet Master password" -AsSecureString
  $encrypted = ConvertFrom-SecureString $secure
  $old = Load-Config
  $keys = @()
  if ($old -and $old.uploadedKeys) { $keys = @($old.uploadedKeys) }
  $cfg = [pscustomobject]@{
    username     = $username.Trim()
    passwordEnc  = $encrypted
    uploadedKeys = $keys
    lastRun      = (Get-Date).ToString("o")
  }
  Save-Config $cfg
  Write-Log "Setup saved for $username. Run the script or the scheduled task to sync."
  Write-Host ""
  Write-Host "Setup complete. Next: check the email match with -List or install the task." -ForegroundColor Green
}

function Do-List {
  $mailbox = Get-OutlookFolder
  $items = $mailbox.Folder.Items
  $items.Sort("[ReceivedTime]", $true)
  $count = [Math]::Min($items.Count, $MaxMessages)
  $shown = 0
  Write-Host ""
  Write-Host "Recent emails with an Excel attachment:" -ForegroundColor Cyan
  for ($i = 1; $i -le $count; $i++) {
    $message = $items.Item($i)
    try {
      if ($message.Class -ne 43) { continue }
      if ($SubjectContains -and -not (Test-Contains ([string]$message.Subject) $SubjectContains)) { continue }
      $attachment = Find-MatchingAttachment $message
      if (-not $attachment) { continue }
      Write-Host ("{0}  |  {1}  |  {2}  |  {3}" -f `
        $message.ReceivedTime.ToString("yyyy-MM-dd HH:mm"), $message.SenderName, $message.Subject, $attachment.FileName)
      $shown++
      if ($shown -ge 12) { break }
    } finally {
      if ($message) { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($message) }
    }
  }
  if ($shown -eq 0) {
    Write-Host "No matching email found." -ForegroundColor Yellow
    Write-Host "Edit `$FolderPath, `$SubjectContains or `$AttachmentNameContains in Outlook-Sales-Sync.ps1." -ForegroundColor Yellow
  }
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($items)
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($mailbox.Folder)
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($mailbox.Namespace)
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($mailbox.Outlook)
  [GC]::Collect()
  [GC]::WaitForPendingFinalizers()
}

function Invoke-SupabaseLogin($cfg) {
  $email = Username-To-Email $cfg.username
  $password = Get-PlainPassword $cfg.passwordEnc
  $body = @{ email = $email; password = $password } | ConvertTo-Json -Compress
  $login = Invoke-RestMethod -Uri "$SupabaseUrl/auth/v1/token?grant_type=password" `
    -Method Post -Headers @{ apikey = $SupabaseKey } -ContentType "application/json" -Body $body
  if (-not $login.access_token) { throw "Fleet Master login failed." }
  return $login.access_token
}

function Upload-ToFleetMaster([string]$token, [string]$localFile, [string]$remoteName) {
  Add-Type -AssemblyName System.Net.Http | Out-Null
  $bytes = [IO.File]::ReadAllBytes($localFile)
  $ext = [IO.Path]::GetExtension($remoteName).ToLower()
  $mime = if ($ext -eq ".xls") { "application/vnd.ms-excel" } else { "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" }
  $uri = "$SupabaseUrl/storage/v1/object/$Bucket/$SalesPrefix/$([uri]::EscapeDataString($remoteName))"
  $client = New-Object System.Net.Http.HttpClient
  try {
    $client.DefaultRequestHeaders.Add("apikey", $SupabaseKey)
    $client.DefaultRequestHeaders.Authorization = New-Object System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", $token)
    $request = New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Post, $uri)
    $request.Headers.Add("x-upsert", "true")
    $content = [System.Net.Http.ByteArrayContent]::new($bytes)
    $content.Headers.ContentType = New-Object System.Net.Http.Headers.MediaTypeHeaderValue($mime)
    $request.Content = $content
    $response = $client.SendAsync($request).Result
    $text = $response.Content.ReadAsStringAsync().Result
    if (-not $response.IsSuccessStatusCode) {
      throw "Upload failed ($([int]$response.StatusCode)): $text"
    }
    return $true
  } finally {
    $client.Dispose()
  }
}

function Do-Sync {
  $cfg = Load-Config
  if (-not $cfg -or -not $cfg.passwordEnc) {
    throw "No Fleet Master login saved. Run Setup-Sales-Sync.bat first."
  }
  Write-Log "Starting sync for $($cfg.username)."
  $token = Invoke-SupabaseLogin $cfg
  Write-Log "Fleet Master login OK."

  $uploaded = @{}
  foreach ($key in @($cfg.uploadedKeys)) { $uploaded[[string]$key] = $true }

  $mailbox = Get-OutlookFolder
  $items = $mailbox.Folder.Items
  $items.Sort("[ReceivedTime]", $true)
  $count = [Math]::Min($items.Count, $MaxMessages)
  $uploadedCount = 0
  $matchingCount = 0

  for ($i = 1; $i -le $count; $i++) {
    $message = $items.Item($i)
    try {
      if ($message.Class -ne 43) { continue }
      if ($SubjectContains -and -not (Test-Contains ([string]$message.Subject) $SubjectContains)) { continue }
      $attachment = Find-MatchingAttachment $message
      if (-not $attachment) { continue }
      $matchingCount++
      $key = "{0}|{1}|{2}" -f $message.EntryID, $attachment.FileName, $attachment.Size
      if ($uploaded.ContainsKey($key) -and -not $Force) { continue }

      $ext = [IO.Path]::GetExtension([string]$attachment.FileName).ToLower()
      $temp = Join-Path $env:TEMP ("FleetMasterSales_" + [guid]::NewGuid().ToString("N") + $ext)
      $attachment.SaveAsFile($temp)
      try {
        $remoteName = "SalesRevenue-" + $message.ReceivedTime.ToString("yyyyMMdd-HHmmss") + "-" +
          ([guid]::NewGuid().ToString("N").Substring(0, 6)) + $ext
        Upload-ToFleetMaster $token $temp $remoteName | Out-Null
        $uploaded[$key] = $true
        $uploadedCount++
        Write-Log ("Uploaded {0} ({1})" -f $attachment.FileName, $remoteName)
      } finally {
        Remove-Item $temp -Force -ErrorAction SilentlyContinue
      }
      if ($uploadedCount -ge $MaxUploads) { break }
    } catch {
      Write-Log "ERROR on message: $($_.Exception.Message)"
    } finally {
      if ($message) { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($message) }
    }
  }

  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($items)
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($mailbox.Folder)
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($mailbox.Namespace)
  [void][Runtime.InteropServices.Marshal]::ReleaseComObject($mailbox.Outlook)
  [GC]::Collect()
  [GC]::WaitForPendingFinalizers()

  $allKeys = @($uploaded.Keys)
  if ($allKeys.Count -gt 500) { $allKeys = $allKeys[($allKeys.Count - 500)..($allKeys.Count - 1)] }
  $cfg.uploadedKeys = $allKeys
  $cfg.lastRun = (Get-Date).ToString("o")
  Save-Config $cfg
  if ($uploadedCount -eq 0) {
    Write-Log "Sync finished. Matching emails scanned: $matchingCount. Nothing new to upload."
  } else {
    Write-Log "Sync finished. Uploaded $uploadedCount sales report(s)."
  }
}

function Start-Watch {
  $mutex = New-Object System.Threading.Mutex($false, "Local\FleetMasterSalesSync")
  if (-not $mutex.WaitOne(0)) {
    Write-Log "Automatic sync is already running. A second copy will close."
    return
  }
  try {
    try {
      if ((Test-Path $LogPath) -and ((Get-Item $LogPath -ErrorAction SilentlyContinue).Length -gt 2MB)) {
        Move-Item -Path $LogPath -Destination ($LogPath + ".old") -Force -ErrorAction SilentlyContinue
      }
    } catch { }
    Write-Log "Automatic sync started. Checking every $IntervalMinutes minutes while this PC is logged on."
    while ($true) {
      try {
        Do-Sync
      } catch {
        Write-Log "SYNC ERROR: $($_.Exception.Message)"
      }
      Start-Sleep -Seconds ([Math]::Max(5, $IntervalMinutes * 60))
    }
  } finally {
    try { $mutex.ReleaseMutex() } catch { }
    $mutex.Dispose()
  }
}

function Do-InstallTask {
  $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
  $action = New-ScheduledTaskAction -Execute "powershell.exe" `
    -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
  $trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(2) `
    -RepetitionInterval (New-TimeSpan -Minutes 30) -RepetitionDuration (New-TimeSpan -Days 9999)
  $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
  $principal = New-ScheduledTaskPrincipal -UserId $identity -LogonType Interactive -RunLevel Limited
  Register-ScheduledTask -TaskName "FleetMaster Sales Sync" -Action $action -Trigger $trigger `
    -Settings $settings -Principal $principal -Force `
    -Description "Uploads the daily Sales Revenue attachment from Outlook to Fleet Master." | Out-Null
  Write-Host "Scheduled task created: FleetMaster Sales Sync (every 30 minutes, while you are logged on)." -ForegroundColor Green
  Write-Log "Scheduled task created: every 30 minutes."
}

try {
  if ($Setup) {
    Do-Setup
    exit 0
  }
  if ($List) {
    Do-List
    exit 0
  }
  if ($InstallTask) {
    Do-InstallTask
    exit 0
  }
  if ($Watch) {
    Start-Watch
    exit 0
  }
  Do-Sync
  exit 0
} catch {
  Write-Log "FATAL: $($_.Exception.Message)"
  Write-Host $_.Exception.Message -ForegroundColor Red
  exit 1
}
