# Opens the scrollbreak browser profile once, for sign-in and the pause extension.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\core.ps1"

$config = Get-ScrollbreakConfig "$PSScriptRoot\config.json"
$profileDir = Join-Path (Initialize-DataDir) 'profile'
$extensionsPage = if ($config.browser -eq 'chrome') { 'chrome://extensions' } else { 'edge://extensions' }
Start-Process (Get-BrowserPath $config.browser) -ArgumentList "$(Get-BrowserArguments $config $profileDir) $extensionsPage"

Write-Host @"

The scrollbreak browser is open. This profile is separate from your normal one.

1. Open the Extensions tab ($extensionsPage) and turn on Developer mode.
2. Choose "Load unpacked" and pick this folder:
   $PSScriptRoot\extension
3. Sign in to TikTok and Instagram in their tabs. scrollbreak never sees your passwords.
"@
