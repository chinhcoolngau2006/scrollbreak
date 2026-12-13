# Installs or updates scrollbreak. Use -Remove to take it out of Claude Code again.
param(
    [switch]$Remove,
    [string]$Settings = (Join-Path $env:USERPROFILE '.claude\settings.json'),
    [string]$ShortcutFolder = [Environment]::GetFolderPath('Desktop')
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\core.ps1"
. "$PSScriptRoot\hooks.ps1"

# The running copy lives outside this folder, so a synced, moved or deleted project cannot break Claude.
$appDir = Join-Path (Initialize-DataDir) 'app'
$shortcut = Join-Path $ShortcutFolder 'scrollbreak.lnk'

if ($Remove) {
    if (Test-Path -LiteralPath $Settings) {
        $backup = Update-Settings $Settings { param($text) Remove-ScrollbreakHooks $text $appDir }
        if ($backup) { Write-Host "Removed the hooks. Backup: $backup" } else { Write-Host 'No scrollbreak hooks found.' }
    }
    if (Test-Path -LiteralPath $shortcut) { Remove-Item -LiteralPath $shortcut }
    Write-Host "Your sign-ins are still in $(Get-DataDir). Delete that folder to remove them."
    return
}

if (Get-Process scrollbreak -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq "$appDir\scrollbreak.exe" }) {
    throw 'Close the scrollbreak button window first, then run this again. Nothing was changed.'
}
& "$PSScriptRoot\build-app.ps1" | Out-Null
New-Item -ItemType Directory -Force -Path $appDir | Out-Null
foreach ($file in 'start.sh', 'stop.sh', 'lib.sh', 'window.ps1', 'core.ps1', 'native.cs', 'setup.ps1', 'scrollbreak.exe') {
    Copy-Item -LiteralPath "$PSScriptRoot\$file" -Destination $appDir -Force
}
Copy-Item -LiteralPath "$PSScriptRoot\extension" -Destination $appDir -Recurse -Force
if (-not (Test-Path -LiteralPath "$appDir\config.json")) { Copy-Item -LiteralPath "$PSScriptRoot\config.json" -Destination $appDir }

$link = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut)
$link.TargetPath = "$appDir\scrollbreak.exe"
$link.WorkingDirectory = $appDir
$link.Save()

$backup = Update-Settings $Settings { param($text) Add-ScrollbreakHooks $text $appDir }
Write-Host "Installed in $appDir"
if ($backup) { Write-Host "Claude settings updated. Backup: $backup" } else { Write-Host 'Claude settings are up to date.' }
