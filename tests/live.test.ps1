# Drives the real scripts with real windows. Leave the mouse and keyboard alone while it runs.
# Uses a copy of the project, a throwaway browser profile and example.com.
param([string]$Work = (Join-Path $env:TEMP 'sb-live'), [int]$Timeout = 45)
$root = Split-Path $PSScriptRoot -Parent
$bash = 'C:\Program Files\Git\bin\bash.exe'
if (Test-Path $Work) { throw "$Work already exists." }
$app = "$Work\app dir"; $data = "$Work\data"
New-Item -ItemType Directory -Force $app | Out-Null
Copy-Item "$root\*.sh", "$root\*.ps1", "$root\*.cs", "$root\config.json" $app
Copy-Item "$root\extension" $app -Recurse
Copy-Item "$root\app" $app -Recurse
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$env:SCROLLBREAK_DATA = $data
. "$root\core.ps1"
if (Test-Path "$root\native.cs") { Add-Type -Path "$root\native.cs" }

$script:failed = 0; $script:count = 0
function Check([string]$Name, [bool]$Ok) {
    $script:count++
    if ($Ok) { "ok   $Name" } else { $script:failed++; "FAIL $Name [window=$(Get-State) front=$(Get-Front)]" }
}
function Set-Config([bool]$Enabled = $true) {
    $c = Get-Content "$root\config.json" -Raw | ConvertFrom-Json
    $c.enabled = $Enabled; $c.urls = @('https://example.com/'); $c.open_delay_seconds = 3
    [IO.File]::WriteAllText("$app\config.json", ($c | ConvertTo-Json -Depth 5))
}
function Get-TestBrowserIds {
    @(Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" |
        Where-Object { $_.CommandLine -like "*$data\profile*" -and $_.CommandLine -notlike '*--type=*' } |
        ForEach-Object { [uint32]$_.ProcessId })
}
function Get-TestWindows { foreach ($id in @(Get-TestBrowserIds)) { [ScrollbreakNative]::FindWindows($id) } }
function Get-State {
    try {
        $w = @(Get-TestWindows)
        if (-not $w.Count) { 'none' } elseif (@($w | Where-Object { [ScrollbreakNative]::IsVisible($_) }).Count) { 'visible' } else { 'hidden' }
    } catch { 'none' }
}
function Get-Front {
    try {
        $id = [ScrollbreakNative]::ProcessOf([ScrollbreakNative]::Front())
        if (@(Get-TestBrowserIds) -contains $id) { 'scrollbreak' } else { (Get-Process -Id $id).ProcessName }
    } catch { 'unknown' }
}
function Wait-For([scriptblock]$Test, [double]$Seconds = $Timeout) {
    $end = (Get-Date).AddSeconds($Seconds)
    do { if (& $Test) { return $true }; Start-Sleep -Milliseconds 250 } while ((Get-Date) -lt $end)
    $false
}
function Send-Hook([string]$Script, [string]$Event, [string]$Session = 's1', [string]$Tool = '') {
    "{`"session_id`":`"$Session`",`"hook_event_name`":`"$Event`",`"tool_name`":`"$Tool`"}" | & $bash "$app\$Script"
}
Add-Type -Namespace SbTest -Name Win -MemberDefinition '[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, int m, IntPtr w, IntPtr l);'
function Get-AppButtonElement {
    $exe.Refresh()
    if ($exe.MainWindowHandle -eq 0) { return }
    $all = [Windows.Automation.AutomationElement]::FromHandle($exe.MainWindowHandle).FindAll("Descendants", [Windows.Automation.Condition]::TrueCondition)
    $all | Where-Object { "ON", "OFF", "Hide" -contains $_.Current.Name } | Select-Object -First 1
}
function Get-AppButton { $b = Get-AppButtonElement; if ($b) { $b.Current.Name } }
function Push-AppButton {
    $clickMessage = 0x00F5
    [void][SbTest.Win]::PostMessage([IntPtr](Get-AppButtonElement).Current.NativeWindowHandle, $clickMessage, 0, 0)
    Start-Sleep -Milliseconds 400
}
function Set-ClaudeFront {
    $h = (Get-Process claude | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1).MainWindowHandle
    if ('ScrollbreakNative' -as [type]) { [ScrollbreakNative]::Switch($h) }
    Start-Sleep -Milliseconds 500
}

try {
    Set-Config; Set-ClaudeFront
    Send-Hook start.sh UserPromptSubmit
    Check 'first prompt opens the window in front' (Wait-For { (Get-State) -eq 'visible' -and (Get-Front) -eq 'scrollbreak' })
    if ($script:failed) { 'Nothing else can be tested without a window.'; return }
    Send-Hook stop.sh Stop; $t = Get-Date
    Check 'stop hides the window and returns to Claude' (Wait-For { (Get-State) -eq 'hidden' -and (Get-Front) -eq 'claude' } 10)
    "     took about $([math]::Round(((Get-Date) - $t).TotalSeconds, 1)) s"

    # A browser that has just started can flash once while Edge swaps its first window. See Known limits.
    Start-Sleep 15
    Send-Hook start.sh UserPromptSubmit; Start-Sleep 1; Send-Hook stop.sh Stop
    Check 'a short reply never shows the window' (-not (Wait-For { (Get-State) -eq 'visible' } 8))

    Send-Hook start.sh UserPromptSubmit
    Check 'second prompt shows the hidden window in front' (Wait-For { (Get-State) -eq 'visible' -and (Get-Front) -eq 'scrollbreak' })
    Send-Hook stop.sh PermissionRequest s1 Bash
    Check 'permission hides the window' (Wait-For { (Get-State) -eq 'hidden' -and (Get-Front) -eq 'claude' } 10)
    Send-Hook start.sh PostToolUse s1 Bash
    Check 'approved tool brings it back' (Wait-For { (Get-State) -eq 'visible' })

    Send-Hook start.sh UserPromptSubmit s2; Send-Hook stop.sh Stop s1; Start-Sleep 4
    Check 'window stays while another session works' ((Get-State) -eq 'visible')
    Send-Hook stop.sh Stop s2
    Check 'window hides after the last session' (Wait-For { (Get-State) -eq 'hidden' } 10)

    $form = Start-Process powershell.exe -PassThru -ArgumentList '-NoProfile', '-Command',
        "Add-Type -AssemblyName System.Windows.Forms; `$f = New-Object Windows.Forms.Form; `$f.Text = 'scrollbreak test'; `$f.TopMost = `$false; [void]`$f.ShowDialog()" -WindowStyle Minimized
    [void](Wait-For { $form.Refresh(); $form.MainWindowHandle -ne 0 -and $form.MainWindowTitle -eq 'scrollbreak test' } 15)
    [ScrollbreakNative]::Switch($form.MainWindowHandle); Start-Sleep 1
    $before = Get-Front
    Send-Hook start.sh UserPromptSubmit
    $shown = Wait-For { (Get-State) -eq 'visible' }
    Check 'another app in front: window appears without taking focus' ($shown -and $before -ne 'claude' -and (Get-Front) -eq $before)
    Send-Hook stop.sh Stop
    Check 'another app in front: hiding leaves focus there' ((Wait-For { (Get-State) -eq 'hidden' } 10) -and (Get-Front) -eq $before)
    Stop-Process -Id $form.Id -Force; Start-Sleep 1; Set-ClaudeFront

    Send-Hook start.sh UserPromptSubmit; [void](Wait-For { (Get-State) -eq 'visible' })
    foreach ($w in @(Get-TestWindows)) { [ScrollbreakNative]::Close($w) }
    Check 'closing by hand removes the window' (Wait-For { (Get-State) -eq 'none' } 10)
    Set-ClaudeFront; Send-Hook stop.sh PermissionRequest s1 Bash; Send-Hook start.sh PostToolUse s1 Bash
    Check 'closed by hand: stays closed for this prompt' (-not (Wait-For { (Get-State) -ne 'none' } 10))
    Send-Hook start.sh UserPromptSubmit
    Check 'closed by hand: next prompt opens it' (Wait-For { (Get-State) -eq 'visible' })

    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$app\window.ps1" -Action hide
    Check 'plain hide respects a working session' ((Get-State) -eq 'visible')
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$app\window.ps1" -Action hide -Force
    Check 'forced hide works while Claude is working' ((Get-State) -eq 'hidden')

    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$app\build-app.ps1" | Out-Null
    Set-ClaudeFront; Send-Hook start.sh UserPromptSubmit; [void](Wait-For { (Get-State) -eq "visible" })
    $exe = Start-Process "$app\scrollbreak.exe" -PassThru
    Check "app opens and says ON" (Wait-For { (Get-AppButton) -eq "ON" } 15)
    Push-AppButton
    Check "app OFF hides the window while Claude works" (Wait-For { (Get-State) -eq "hidden" } 10)
    Check "app shows OFF and saves it" ((Get-AppButton) -eq "OFF" -and -not (Get-ScrollbreakConfig "$app\config.json").enabled)
    Set-ClaudeFront; Send-Hook start.sh UserPromptSubmit
    Check "app OFF: next prompt shows nothing" (-not (Wait-For { (Get-State) -eq "visible" } 9))
    Push-AppButton
    Check "app shows ON and saves it" ((Get-AppButton) -eq "ON" -and (Get-ScrollbreakConfig "$app\config.json").enabled)
    Set-ClaudeFront; Send-Hook start.sh UserPromptSubmit
    Check "app ON: next prompt shows the window" (Wait-For { (Get-State) -eq "visible" })
    Stop-Process -Id $exe.Id; Send-Hook stop.sh Stop; [void](Wait-For { (Get-State) -eq "hidden" } 10)

    Set-ClaudeFront; Send-Hook start.sh UserPromptSubmit s2; [void](Wait-For { (Get-State) -eq "visible" })
    Send-Hook start.sh UserPromptSubmit s1; Start-Sleep 6
    foreach ($w in @(Get-TestWindows)) { [ScrollbreakNative]::Close($w) }; [void](Wait-For { (Get-State) -eq "none" } 10)
    Set-ClaudeFront; Send-Hook stop.sh PermissionRequest s1 Bash; Send-Hook start.sh PostToolUse s1 Bash
    Check "opened by another session, closed by hand: stays closed" (-not (Wait-For { (Get-State) -ne "none" } 10))
    Send-Hook stop.sh Stop s2; Send-Hook stop.sh Stop s1

    Set-ClaudeFront; Send-Hook start.sh UserPromptSubmit; [void](Wait-For { (Get-State) -eq "visible" })
    [IO.File]::WriteAllText("$data\state\sessions\crashed", "working x")
    (Get-Item "$data\state\sessions\crashed").LastWriteTime = (Get-Date).AddMinutes(-40)
    Send-Hook stop.sh Stop
    Check "a crashed session does not keep the window open" (Wait-For { (Get-State) -eq "hidden" } 10)
    Remove-Item "$data\state\sessions\crashed"

    Set-ClaudeFront; Send-Hook start.sh UserPromptSubmit; [void](Wait-For { (Get-State) -eq "visible" })
    Save-Process "$data\state\setup" $PID
    Send-Hook stop.sh Stop; Start-Sleep 5
    Check "setup in progress: nothing hides the window" ((Get-State) -eq "visible")
    Remove-Item "$data\state\setup"; Send-Hook stop.sh Stop
    Check "setup finished: hiding works again" (Wait-For { (Get-State) -eq "hidden" } 10)

    Set-Config $false; Set-ClaudeFront; Send-Hook start.sh UserPromptSubmit
    Check 'disabled: nothing appears' (-not (Wait-For { (Get-State) -eq 'visible' } 9))
    Send-Hook stop.sh Stop; Start-Sleep 3
    Check 'no errors logged so far' (-not (Test-Path "$data\state\scrollbreak.log"))
    Set-Config; Set-ClaudeFront; Send-Hook start.sh UserPromptSubmit; [void](Wait-For { (Get-State) -eq "visible" })
    [IO.File]::WriteAllText("$app\config.json", '{"urls": [')
    Send-Hook stop.sh Stop
    Check "broken config: the window still hides" (Wait-For { (Get-State) -eq "hidden" } 10)
    Send-Hook start.sh UserPromptSubmit
    Check 'broken config: error is logged' (Wait-For { Test-Path "$data\state\scrollbreak.log" } 10)
    Check 'broken config: nothing appears' ((Get-State) -ne 'visible')

    foreach ($w in @(Get-TestWindows)) { [ScrollbreakNative]::Show($w, 5) }
    $exe = Start-Process "$app\scrollbreak.exe" -PassThru
    [void](Wait-For { (Get-AppButton) -eq "Hide" } 15); Push-AppButton
    Check "broken config: the app can still hide the window" (Wait-For { (Get-State) -eq "hidden" } 10)
    Stop-Process -Id $exe.Id -Force

    Set-Config
    $setup = Start-Process powershell.exe -PassThru -WindowStyle Hidden -RedirectStandardOutput "$Work\setup.out" -RedirectStandardError "$Work\setup.err" -ArgumentList "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$app\setup.ps1`""
    $opened = Wait-For { (Get-State) -eq "visible" -and (Test-Path "$data\state\setup") } 120
    Check "setup opens the browser and marks itself" $opened
    if (-not $opened) { Get-Content "$Work\setup.out", "$Work\setup.err" }
    Start-Sleep 16; foreach ($w in @(Get-TestWindows)) { [ScrollbreakNative]::Close($w) }
    Check "closing the window ends setup and the browser" (Wait-For { $setup.HasExited -and -not @(Get-TestBrowserIds).Count -and -not (Test-Path "$data\state\setup") } 60)
} finally {
    Remove-Item "$data\state\sessions\*" -ErrorAction SilentlyContinue
    if ($exe -and -not $exe.HasExited) { Stop-Process -Id $exe.Id -Force }
    if ($form -and -not $form.HasExited) { Stop-Process -Id $form.Id -Force }
    Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" | Where-Object { $_.CommandLine -like "*$data\profile*" } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    # Files stay locked for a moment after the browser and the scripts exit.
    for ($i = 0; (Test-Path $Work) -and $i -lt 15; $i++) { Start-Sleep 1; Remove-Item -LiteralPath $Work -Recurse -Force -ErrorAction SilentlyContinue }
    "$($script:count) checks, $($script:failed) failed"
}
exit $script:failed
