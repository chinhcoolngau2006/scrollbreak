# Shared functions. Nothing here touches windows.

function Get-ScrollbreakConfig([string]$Path) {
    $config = [IO.File]::ReadAllText($Path) | ConvertFrom-Json -ErrorAction Stop
    $defaults = @{
        enabled            = $true
        browser            = 'msedge'
        terminal_app       = 'claude'
        open_delay_seconds = 8
        window             = New-Object psobject -Property @{ width = 1000; height = 780 }
    }
    foreach ($name in $defaults.Keys) {
        if ($null -eq $config.$name) {
            $config | Add-Member -NotePropertyName $name -NotePropertyValue $defaults[$name] -Force
        }
    }
    if (@($config.urls).Count -eq 0 -or -not $config.urls) { throw 'config.json: "urls" is empty.' }
    $config
}

function Get-BrowserPath([string]$Browser) {
    if ('msedge', 'chrome' -notcontains $Browser) { throw "config.json: unknown browser '$Browser'. Use msedge or chrome." }
    foreach ($hive in 'HKLM:', 'HKCU:') {
        $key = "$hive\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$Browser.exe"
        if (Test-Path $key) { return (Get-ItemProperty $key).'(default)'.Trim('"') }
    }
    throw "$Browser is not installed."
}

# The screen without the taskbar, in the same units the browser uses.
function Get-ScreenArea {
    Add-Type -AssemblyName System.Windows.Forms
    [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
}

# Centres the window unless the config sets a position.
function Get-WindowBounds($Window, $Screen) {
    $width = [Math]::Min([int]$Window.width, $Screen.Width)
    $height = [Math]::Min([int]$Window.height, $Screen.Height)
    New-Object psobject -Property @{
        width  = $width
        height = $height
        x      = if ($null -ne $Window.x) { [int]$Window.x } else { $Screen.X + [int][Math]::Floor(($Screen.Width - $width) / 2) }
        y      = if ($null -ne $Window.y) { [int]$Window.y } else { $Screen.Y + [int][Math]::Floor(($Screen.Height - $height) / 2) }
    }
}

function Get-BrowserArguments($Config, [string]$ProfileDir, [string]$ExtensionDir) {
    foreach ($url in $Config.urls) {
        # Anything else could be read as a browser switch.
        if ($url -notmatch '^https?://[^\s"]+$') { throw "config.json: '$url' is not a web address." }
    }
    $w = Get-WindowBounds $Config.window (Get-ScreenArea)
    @(
        "--user-data-dir=`"$ProfileDir`""
        '--no-first-run'
        '--no-default-browser-check'
        "--window-position=$($w.x),$($w.y)"
        "--window-size=$($w.width),$($w.height)"
        if ($ExtensionDir) { "--load-extension=`"$ExtensionDir`"" }
        '--new-window'
        $Config.urls
    ) -join ' '
}

function Get-DataDir {
    if ($env:SCROLLBREAK_DATA) { $env:SCROLLBREAK_DATA } else { Join-Path $env:USERPROFILE '.scrollbreak' }
}

# Holds sign-ins, so it lives outside the project and hides itself from Git.
function Initialize-DataDir {
    $dir = Get-DataDir
    foreach ($sub in 'state\sessions', 'state\shown', 'profile') {
        New-Item -ItemType Directory -Force -Path (Join-Path $dir $sub) | Out-Null
    }
    $ignore = Join-Path $dir '.gitignore'
    if (-not (Test-Path -LiteralPath $ignore)) { [IO.File]::WriteAllText($ignore, "*`n") }
    $dir
}

# Session files hold one line: "working <token>" or "waiting <tool>".
# Hooks delete and replace these files at any moment, so never lock them.
function Open-SharedRead([string]$Path) {
    New-Object IO.FileStream($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
}

function Read-SessionFile([string]$Path) {
    try {
        $reader = New-Object IO.StreamReader(Open-SharedRead $Path)
        try { $reader.ReadToEnd().Trim() } finally { $reader.Dispose() }
    } catch { '' }
}

function Test-SessionToken([string]$StateDir, [string]$Session, [string]$Token) {
    (Read-SessionFile "$StateDir\sessions\$Session") -ceq "working $Token"
}

# Crashed sessions never remove their file. Working ones refresh it with every tool call,
# so ignore files that are older than 30 minutes or than Claude itself.
function Test-AnyWorking([string]$StateDir, [datetime]$Now, [datetime]$ClaudeStarted) {
    foreach ($file in @(Get-ChildItem -LiteralPath "$StateDir\sessions" -File -ErrorAction SilentlyContinue)) {
        if ($file.LastWriteTime -lt $ClaudeStarted -or ($Now - $file.LastWriteTime).TotalMinutes -ge 30) { continue }
        if ((Read-SessionFile $file.FullName).StartsWith('working ')) { return $true }
    }
    $false
}

function Get-ShowDecision(
    [bool]$TokenValid, [bool]$Enabled,
    [ValidateSet('none', 'hidden', 'visible')][string]$Window,
    [ValidateSet('claude', 'scrollbreak', 'other')][string]$Front,
    [double]$IdleSeconds, [bool]$AlreadyShown
) {
    if (-not $TokenValid -or -not $Enabled -or $Window -eq 'visible') { return 'stop' }
    $idle = $IdleSeconds -ge 2
    if ($Window -eq 'none') {
        if ($AlreadyShown) { return 'stop' }   # the user closed it during this prompt
        # A starting browser always takes focus, so only launch over an idle Claude.
        if ($Front -eq 'claude' -and $idle) { return 'launch' }
        return 'wait'
    }
    if ($Front -eq 'other') { return 'show-nofocus' }
    if ($idle) { 'show-focus' } else { 'wait' }
}

function Get-HideDecision(
    [bool]$AnyWorking, [bool]$Force,
    [ValidateSet('none', 'hidden', 'visible')][string]$Window,
    [ValidateSet('claude', 'scrollbreak', 'other')][string]$Front,
    [double]$IdleSeconds, [double]$WaitedSeconds
) {
    if ($Window -ne 'visible' -or ($AnyWorking -and -not $Force)) { return 'none' }
    if ($Front -ne 'scrollbreak') { return 'hide' }
    # The user may be typing in the window. Let them pause first, or the rest lands in Claude.
    if (-not $Force -and $IdleSeconds -lt 1 -and $WaitedSeconds -lt 5) { return 'wait' }
    'switch-then-hide'
}

# The browser loads the extension from its folder on every start, so it needs a short, permanent path.
function Copy-Extension([string]$Source, [string]$DataDir) {
    $target = Join-Path $DataDir 'extension'
    New-Item -ItemType Directory -Force -Path $target | Out-Null
    Copy-Item -Path "$Source\*" -Destination $target -Force
    $target
}

# Compiling takes about half a second, so keep the result. The name changes with the source.
function Get-NativeLibrary([string]$Source, [string]$DataDir) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $hash = [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($Source))).Replace('-', '').Substring(0, 16)
    $library = Join-Path $DataDir "native-$hash.dll"
    if (-not (Test-Path -LiteralPath $library)) {
        $temp = Join-Path $DataDir "native-$PID.tmp.dll"
        Add-Type -Path $Source -OutputAssembly $temp
        # Another script may have finished first; its copy is just as good.
        try { [IO.File]::Move($temp, $library) } catch { Remove-Item -LiteralPath $temp -ErrorAction SilentlyContinue }
    }
    $library
}

# Remembers a process in a file. The start time guards against reused ids.
function Save-Process([string]$Path, [int]$Id) {
    [IO.File]::WriteAllText($Path, "$Id $((Get-Process -Id $Id).StartTime.Ticks)")
}

function Get-SavedProcess([string]$Path, [string]$Name) {
    try {
        $id, $ticks = [IO.File]::ReadAllText($Path).Trim() -split ' '
        $process = Get-Process -Id ([int]$id) -ErrorAction Stop
        if ($process.ProcessName -eq $Name -and $process.StartTime.Ticks -eq [long]$ticks) { return [uint32]$id }
    } catch { }
    [uint32]0
}

# Hiding must work even when config.json is broken, or the window would be stuck on screen.
function Get-HideConfig([string]$Path) {
    try { Get-ScrollbreakConfig $Path }
    catch { New-Object psobject -Property @{ browser = 'msedge'; terminal_app = 'claude'; problem = $_.Exception.Message } }
}

# Main processes of the browser that uses this profile, without its helpers.
function Get-BrowserIds([string]$Browser, [string]$ProfileDir) {
    Get-CimInstance Win32_Process -Filter "Name='$Browser.exe'" | Where-Object {
        $_.CommandLine -and $_.CommandLine.IndexOf($ProfileDir, [StringComparison]::OrdinalIgnoreCase) -ge 0 -and
        $_.CommandLine -notlike '*--type=*'
    } | ForEach-Object { [uint32]$_.ProcessId }
}
