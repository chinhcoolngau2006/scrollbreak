# Opens the scrollbreak browser profile once, for sign-in.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\core.ps1"

$config = Get-ScrollbreakConfig "$PSScriptRoot\config.json"
# The video strip is too narrow for signing in.
$config.window = New-Object psobject -Property @{ x = 100; y = 20; width = 1100; height = 720 }
$dataDir = Initialize-DataDir
$extension = Copy-Extension "$PSScriptRoot\extension" $dataDir
Start-Process (Get-BrowserPath $config.browser) -ArgumentList (Get-BrowserArguments $config (Join-Path $dataDir 'profile') $extension)

Write-Host @"

The scrollbreak browser is open. This profile is separate from your normal one.
Sign in to TikTok and Instagram in their tabs. scrollbreak never sees your passwords.
"@
if ($config.browser -eq 'chrome') {
    Write-Host @"

Chrome does not load the pause extension by itself. Type chrome://extensions in a new tab,
turn on Developer mode, choose "Load unpacked" and pick this folder:
$extension
Then reload the three site tabs.
"@
}
