param([int]$AppPid, [string]$Archive, [string]$InstallDir, [string]$WorkDir)
$ErrorActionPreference = 'Stop'
$log = Join-Path $WorkDir 'update.log'
Start-Transcript -Path $log -Force | Out-Null
$stage = Join-Path $WorkDir 'stage'
$backup = "$InstallDir.crm-previous"
try {
  Expand-Archive -LiteralPath $Archive -DestinationPath $stage -Force
  $root = Join-Path $stage 'Чистое место CRM'
  if (-not (Test-Path -LiteralPath (Join-Path $root 'CleanPlaceCRM.exe'))) { throw 'Invalid application package.' }
  [System.IO.File]::WriteAllText((Join-Path $WorkDir 'ready'), 'ready')
  Wait-Process -Id $AppPid -ErrorAction SilentlyContinue
  if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Recurse -Force }
  Copy-Item -LiteralPath $InstallDir -Destination $backup -Recurse -Force
  try {
    Copy-Item -Path (Join-Path $root '*') -Destination $InstallDir -Recurse -Force
    Start-Process -FilePath (Join-Path $InstallDir 'CleanPlaceCRM.exe') -WorkingDirectory $InstallDir -ErrorAction Stop
  } catch {
    Copy-Item -Path (Join-Path $backup '*') -Destination $InstallDir -Recurse -Force
    Start-Process -FilePath (Join-Path $InstallDir 'CleanPlaceCRM.exe') -WorkingDirectory $InstallDir -ErrorAction SilentlyContinue
    throw
  }
} catch {
  if (-not (Get-Process -Id $AppPid -ErrorAction SilentlyContinue)) {
    Start-Process -FilePath (Join-Path $InstallDir 'CleanPlaceCRM.exe') -WorkingDirectory $InstallDir -ErrorAction SilentlyContinue
  }
  Write-Error $_
  exit 1
} finally { Stop-Transcript | Out-Null }
