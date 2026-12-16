param([int]$AppPid, [string]$Archive, [string]$InstallDir, [string]$WorkDir)
$ErrorActionPreference = 'Stop'
$log = Join-Path $WorkDir 'update.log'
Start-Transcript -Path $log -Force | Out-Null
$stage = Join-Path $WorkDir 'stage'
$incoming = "$InstallDir.crm-incoming"
$backup = "$InstallDir.crm-previous"
$movedOld = $false
try {
  Expand-Archive -LiteralPath $Archive -DestinationPath $stage -Force
  $root = Join-Path $stage 'Чистое место CRM'
  if (-not (Test-Path -LiteralPath (Join-Path $root 'CleanPlaceCRM.exe'))) {
    throw 'Invalid application package.'
  }
  # Stage next to the installation so the final rename stays on one volume.
  if (Test-Path -LiteralPath $incoming) { Remove-Item -LiteralPath $incoming -Recurse -Force }
  Copy-Item -LiteralPath $root -Destination $incoming -Recurse -Force
  [System.IO.File]::WriteAllText((Join-Path $WorkDir 'ready'), 'ready')
  Wait-Process -Id $AppPid -ErrorAction SilentlyContinue
  if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Recurse -Force }
  Move-Item -LiteralPath $InstallDir -Destination $backup
  $movedOld = $true
  Move-Item -LiteralPath $incoming -Destination $InstallDir
  Start-Process -FilePath (Join-Path $InstallDir 'CleanPlaceCRM.exe') -WorkingDirectory $InstallDir -ErrorAction Stop
} catch {
  if ($movedOld) {
    if (Test-Path -LiteralPath $InstallDir) { Remove-Item -LiteralPath $InstallDir -Recurse -Force }
    Move-Item -LiteralPath $backup -Destination $InstallDir
    Start-Process -FilePath (Join-Path $InstallDir 'CleanPlaceCRM.exe') -WorkingDirectory $InstallDir -ErrorAction SilentlyContinue
  } elseif (-not (Get-Process -Id $AppPid -ErrorAction SilentlyContinue)) {
    Start-Process -FilePath (Join-Path $InstallDir 'CleanPlaceCRM.exe') -WorkingDirectory $InstallDir -ErrorAction SilentlyContinue
  }
  Write-Error $_
  exit 1
} finally { Stop-Transcript | Out-Null }
