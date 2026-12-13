# Opens the scrollbreak browser for sign-in and waits until its window is closed.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\core.ps1"

$config = Get-ScrollbreakConfig "$PSScriptRoot\config.json"
# The video strip is too narrow for signing in.
$config.window = New-Object psobject -Property @{ x = 100; y = 20; width = 1100; height = 720 }
$dataDir = Initialize-DataDir
$profileDir = Join-Path $dataDir 'profile'
$mark = Join-Path $dataDir 'state\setup'
$extension = Copy-Extension "$PSScriptRoot\extension" $dataDir
Add-Type -Path (Get-NativeLibrary "$PSScriptRoot\native.cs" $dataDir)

# Every process of this profile, helpers included.
function Get-ProfileIds {
    Get-CimInstance Win32_Process -Filter "Name='$($config.browser).exe'" |
        Where-Object { $_.CommandLine -and $_.CommandLine.IndexOf($profileDir, [StringComparison]::OrdinalIgnoreCase) -ge 0 } |
        ForEach-Object { [int]$_.ProcessId }
}

function Get-SetupWindows {
    foreach ($id in @(Get-BrowserIds $config.browser $profileDir)) { [ScrollbreakNative]::FindWindows($id) }
}

# Without windows the browser can stay in the background, with old settings.
# It saves sign-ins within 30 seconds, so give it time to quit by itself.
function Stop-Browser {
    foreach ($w in @(Get-SetupWindows)) { [ScrollbreakNative]::Close($w) }
    $end = (Get-Date).AddSeconds(40)
    while (@(Get-BrowserIds $config.browser $profileDir).Count -and (Get-Date) -lt $end) { Start-Sleep -Milliseconds 500 }
    foreach ($id in @(Get-ProfileIds)) { Stop-Process -Id $id -Force -ErrorAction SilentlyContinue }
    # A launch while the old browser is still disappearing would go nowhere.
    $end = (Get-Date).AddSeconds(30)
    while (@(Get-ProfileIds).Count -and (Get-Date) -lt $end) { Start-Sleep -Milliseconds 500 }
}

function Start-SetupBrowser {
    foreach ($try in 1..3) {
        Start-Process (Get-BrowserPath $config.browser) -ArgumentList (Get-BrowserArguments $config $profileDir $extension)
        foreach ($i in 1..40) {
            Start-Sleep -Milliseconds 250
            if (@(Get-SetupWindows).Count) { return }
        }
    }
    throw 'The browser did not open a window.'
}

# Hooks leave the window alone while this mark exists and this script is running.
Save-Process $mark $PID
try {
    if (@(Get-BrowserIds $config.browser $profileDir).Count) {
        Write-Host 'Closing the running scrollbreak browser first. This can take up to 40 seconds.'
        Stop-Browser
    }
    Start-SetupBrowser

    Write-Host @"

The scrollbreak browser is open. This profile is separate from your normal one.
Sign in to the sites in their tabs. scrollbreak never sees your passwords.
"@
    if ($config.browser -eq 'chrome') {
        Write-Host @"

Chrome does not load the pause extension by itself. Type chrome://extensions in a new tab,
turn on Developer mode, choose "Load unpacked" and pick this folder:
$extension
Then reload the site tabs.
"@
    }
    Write-Host "`nClose the browser window when you are done."

    Start-Sleep -Seconds 15   # the browser swaps its first window while starting
    while (@(Get-SetupWindows).Count) { Start-Sleep -Seconds 1 }
    Write-Host 'Saving your sign-ins...'
    Stop-Browser
    Write-Host 'Done.'
} finally {
    Remove-Item -LiteralPath $mark -ErrorAction SilentlyContinue
}
