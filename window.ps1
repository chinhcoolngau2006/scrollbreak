# Shows or hides the scrollbreak window. Started in the background by the hooks and the app.
param(
    [Parameter(Mandatory)][ValidateSet('show', 'hide')][string]$Action,
    [string]$Session, [string]$Token, [switch]$Force
)
$ErrorActionPreference = 'Stop'
$HIDE = 0; $SHOW = 5; $SHOW_NO_FOCUS = 8
. "$PSScriptRoot\core.ps1"

function Get-BrowserIds {
    Get-CimInstance Win32_Process -Filter "Name='$($config.browser).exe'" | Where-Object {
        $_.CommandLine -and $_.CommandLine.IndexOf("$profileDir", [StringComparison]::OrdinalIgnoreCase) -ge 0 -and
        $_.CommandLine -notlike '*--type=*'
    } | ForEach-Object { [uint32]$_.ProcessId }
}

function Find-Browser {
    $cached = Get-CachedBrowser $stateDir $config.browser
    if ($cached -and [ScrollbreakNative]::FindWindows($cached).Count) { return $cached }
    # A second launch exits after handing over, so prefer the process that owns windows.
    foreach ($id in @(Get-BrowserIds)) {
        if ([ScrollbreakNative]::FindWindows($id).Count) { Save-BrowserId $stateDir $id; return $id }
    }
    [uint32]0
}

function Get-Windows([uint32]$Browser) { if ($Browser) { [ScrollbreakNative]::FindWindows($Browser) } }

function Get-WindowState([uint32]$Browser) {
    $windows = @(Get-Windows $Browser)
    if (-not $windows.Count) { return 'none' }
    foreach ($w in $windows) { if ([ScrollbreakNative]::IsVisible($w)) { return 'visible' } }
    'hidden'
}

function Get-FrontApp([uint32]$Browser) {
    $id = [ScrollbreakNative]::ProcessOf([ScrollbreakNative]::Front())
    if ($Browser -and $id -eq $Browser) { return 'scrollbreak' }
    $process = Get-Process -Id $id -ErrorAction SilentlyContinue
    if ($process -and $process.ProcessName -eq $config.terminal_app) { 'claude' } else { 'other' }
}

# One script at a time, so a launch can never finish after the hide that should follow it.
function Invoke-Locked([scriptblock]$Body) {
    $mutex = New-Object Threading.Mutex($false, 'Local\scrollbreak')
    try { [void]$mutex.WaitOne() } catch [Threading.AbandonedMutexException] { }
    try { & $Body } finally { $mutex.ReleaseMutex(); $mutex.Dispose() }
}

function Start-Browser {
    $extension = Copy-Extension "$PSScriptRoot\extension" $dataDir
    Start-Process (Get-BrowserPath $config.browser) -ArgumentList (Get-BrowserArguments $config $profileDir $extension)
    foreach ($i in 1..60) {
        Start-Sleep -Milliseconds 250
        $id = Find-Browser
        if ($id -and (Get-WindowState $id) -eq 'visible') { return $id }
    }
    throw 'The browser did not open a window within 15 seconds.'
}

function Show-Windows([uint32]$Browser, [int]$Command) {
    foreach ($w in @(Get-Windows $Browser)) { [ScrollbreakNative]::Show($w, $Command) }
}

# Returns $true when there is nothing left to do.
function Step-Show {
    $script:config = Get-ScrollbreakConfig $configPath
    $facts = @{
        TokenValid   = Test-SessionToken $stateDir $Session $Token
        Enabled      = $config.enabled
        Window       = Get-WindowState $script:browser
        Front        = Get-FrontApp $script:browser
        IdleSeconds  = [ScrollbreakNative]::IdleSeconds()
        AlreadyShown = Test-Path -LiteralPath $shownFile
    }
    $decision = Get-ShowDecision @facts
    if ($decision -eq 'launch') {
        # Another session may have opened it since the last look.
        $script:browser = Find-Browser
        $facts.Window = Get-WindowState $script:browser
        $decision = Get-ShowDecision @facts
    }
    switch ($decision) {
        'wait' { return $false }
        'stop' { return $true }
        'launch' { $script:browser = Start-Browser }
        'show-focus' {
            Show-Windows $script:browser $SHOW
            [ScrollbreakNative]::Switch(@(Get-Windows $script:browser)[0])
        }
        'show-nofocus' { Show-Windows $script:browser $SHOW_NO_FOCUS }
    }
    [IO.File]::WriteAllText($shownFile, '')
    $true
}

function Step-Hide {
    $browser = Find-Browser
    $facts = @{
        AnyWorking = Test-AnyWorking $stateDir (Get-Date)
        Force      = [bool]$Force
        Window     = Get-WindowState $browser
        Front      = Get-FrontApp $browser
    }
    $decision = Get-HideDecision @facts
    if ($decision -eq 'none') { return }
    if ($decision -eq 'switch-then-hide') {
        $target = Get-Process -Name $config.terminal_app -ErrorAction SilentlyContinue |
            Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
        # Switch first: once the window in front is hidden, Windows refuses to change focus.
        for ($i = 0; $target -and $i -lt 5 -and (Get-FrontApp $browser) -eq 'scrollbreak'; $i++) {
            [ScrollbreakNative]::Switch($target.MainWindowHandle)
            Start-Sleep -Milliseconds 100
        }
    }
    Show-Windows $browser $HIDE
}

# Edge opens a placeholder window first and swaps it for the real one seconds later.
function Test-BrowserStarting {
    $id = Get-CachedBrowser $stateDir $config.browser
    $id -and ((Get-Date) - (Get-Process -Id $id).StartTime).TotalSeconds -lt 15
}

try {
    $dataDir = Initialize-DataDir
    $stateDir = Join-Path $dataDir 'state'
    $profileDir = Join-Path $dataDir 'profile'
    $configPath = "$PSScriptRoot\config.json"
    $config = Get-ScrollbreakConfig $configPath
    Add-Type -Path (Get-NativeLibrary "$PSScriptRoot\native.cs" $dataDir)

    if ($Action -eq 'hide') {
        Invoke-Locked { Step-Hide }
        while (Test-BrowserStarting) {
            Start-Sleep -Milliseconds 200
            Invoke-Locked { Step-Hide }
        }
    } else {
        $shownFile = "$stateDir\shown\$Session"
        Start-Sleep -Seconds $config.open_delay_seconds
        $browser = Find-Browser
        $giveUp = (Get-Date).AddHours(3)
        while ((Get-Date) -lt $giveUp -and -not (Invoke-Locked { Step-Show })) { Start-Sleep -Milliseconds 500 }
    }
} catch {
    try {
        $log = Join-Path (Get-DataDir) 'state\scrollbreak.log'
        [IO.File]::AppendAllText($log, "$(Get-Date -Format s) $Action $($_.Exception.Message)`r`n")
    } catch { }
}
exit 0
