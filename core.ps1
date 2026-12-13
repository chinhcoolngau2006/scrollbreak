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

function Get-BrowserArguments($Config, [string]$ProfileDir) {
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
