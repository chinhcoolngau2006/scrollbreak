# Shared functions. Nothing here touches windows.

function Get-ScrollbreakConfig([string]$Path) {
    $config = [IO.File]::ReadAllText($Path) | ConvertFrom-Json -ErrorAction Stop
    $defaults = @{
        enabled            = $true
        browser            = 'msedge'
        terminal_app       = 'claude'
        open_delay_seconds = 8
        window             = New-Object psobject -Property @{ x = 0; y = 0; width = 500; height = 800 }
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

function Get-BrowserArguments($Config, [string]$ProfileDir, [string]$ExtensionDir) {
    foreach ($url in $Config.urls) {
        # Anything else could be read as a browser switch.
        if ($url -notmatch '^https?://[^\s"]+$') { throw "config.json: '$url' is not a web address." }
    }
    $w = $Config.window
    @(
        "--user-data-dir=`"$ProfileDir`""
        '--no-first-run'
        '--no-default-browser-check'
        "--window-position=$([int]$w.x),$([int]$w.y)"
        "--window-size=$([int]$w.width),$([int]$w.height)"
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
function Read-SessionFile([string]$Path) {
    # A hook can delete or replace the file at any moment.
    try { [IO.File]::ReadAllText($Path).Trim() } catch { '' }
}

function Test-SessionToken([string]$StateDir, [string]$Session, [string]$Token) {
    (Read-SessionFile "$StateDir\sessions\$Session") -ceq "working $Token"
}

function Test-AnyWorking([string]$StateDir, [datetime]$Now) {
    # Sessions that crashed never remove their file, so old ones do not count.
    foreach ($file in @(Get-ChildItem -LiteralPath "$StateDir\sessions" -File -ErrorAction SilentlyContinue)) {
        if (($Now - $file.LastWriteTime).TotalHours -lt 3 -and (Read-SessionFile $file.FullName).StartsWith('working ')) { return $true }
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
    [ValidateSet('claude', 'scrollbreak', 'other')][string]$Front
) {
    if ($Window -ne 'visible' -or ($AnyWorking -and -not $Force)) { return 'none' }
    if ($Front -eq 'scrollbreak') { 'switch-then-hide' } else { 'hide' }
}

# The browser loads the extension from its folder on every start, so it needs a short, permanent path.
function Copy-Extension([string]$Source, [string]$DataDir) {
    $target = Join-Path $DataDir 'extension'
    New-Item -ItemType Directory -Force -Path $target | Out-Null
    Copy-Item -Path "$Source\*" -Destination $target -Force
    $target
}
