# Opens the scrollbreak browser profile once, for sign-in and the pause extension.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\core.ps1"

$config = Get-ScrollbreakConfig "$PSScriptRoot\config.json"
$dataDir = Initialize-DataDir
$profileDir = Join-Path $dataDir "profile"
$extension = Copy-Extension "$PSScriptRoot\extension" $dataDir
$extensionsPage = if ($config.browser -eq 'chrome') { 'chrome://extensions' } else { 'edge://extensions' }
Start-Process (Get-BrowserPath $config.browser) -ArgumentList "$(Get-BrowserArguments $config $profileDir) $extensionsPage"

Write-Host @"

The scrollbreak browser is open. This profile is separate from your normal one.

1. Open the Extensions tab ($extensionsPage) and turn on Developer mode.
2. Choose "Load unpacked" and pick this folder:
   $extension
3. Sign in to TikTok and Instagram in their tabs. scrollbreak never sees your passwords.
"@
