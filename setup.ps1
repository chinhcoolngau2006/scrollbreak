# Opens the scrollbreak browser profile once, for sign-in and the pause extension.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\core.ps1"

$config = Get-ScrollbreakConfig "$PSScriptRoot\config.json"
# The video strip is too narrow for the Extensions page.
$config.window = New-Object psobject -Property @{ x = 100; y = 20; width = 1100; height = 720 }
$dataDir = Initialize-DataDir
$extension = Copy-Extension "$PSScriptRoot\extension" $dataDir
Start-Process (Get-BrowserPath $config.browser) -ArgumentList (Get-BrowserArguments $config (Join-Path $dataDir 'profile'))

# Browsers refuse to open this page from a command line, so the user has to type it.
$extensionsPage = if ($config.browser -eq 'chrome') { 'chrome://extensions' } else { 'edge://extensions' }
Write-Host @"

The scrollbreak browser is open. This profile is separate from your normal one.

1. Open a new tab, type $extensionsPage and press Enter.
2. Turn on Developer mode, choose "Load unpacked" and pick this folder:
   $extension
3. Sign in to TikTok and Instagram in their tabs. scrollbreak never sees your passwords.
4. Reload the three site tabs, so the extension applies to them.
"@
