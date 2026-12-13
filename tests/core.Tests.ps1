$root = Split-Path $PSScriptRoot -Parent
. "$root\core.ps1"

function New-ConfigFile([string]$Name, [string]$Text) {
    $path = Join-Path $TestDrive $Name
    [IO.File]::WriteAllText($path, $Text)
    $path
}

Describe 'Get-ScrollbreakConfig' {
    It 'reads the shipped config' {
        $c = Get-ScrollbreakConfig "$root\config.json"
        $c.urls.Count | Should Be 3
        $c.open_delay_seconds | Should Be 8
    }
    It 'defaults the delay to 8 and enabled to true' {
        $c = Get-ScrollbreakConfig (New-ConfigFile 'min.json' '{"urls":["https://a.test"],"browser":"msedge","terminal_app":"claude"}')
        $c.open_delay_seconds | Should Be 8
        $c.enabled | Should Be $true
    }
    It 'keeps enabled false' {
        (Get-ScrollbreakConfig (New-ConfigFile 'off.json' '{"enabled":false,"urls":["https://a.test"]}')).enabled | Should Be $false
    }
    It 'throws on broken JSON' {
        $p = New-ConfigFile 'broken.json' '{"urls": ['
        { Get-ScrollbreakConfig $p } | Should Throw
    }
    It 'throws on empty urls' {
        $p = New-ConfigFile 'nourls.json' '{"urls": []}'
        { Get-ScrollbreakConfig $p } | Should Throw
    }
}

Describe 'Get-BrowserPath' {
    It 'finds Edge' { Test-Path (Get-BrowserPath 'msedge') | Should Be $true }
    It 'rejects an unknown browser' { { Get-BrowserPath 'calc' } | Should Throw }
}

Describe 'Get-BrowserArguments' {
    $cfg = Get-ScrollbreakConfig "$root\config.json"
    $cfg.window = New-Object psobject -Property @{ x = 1036; y = 0; width = 500; height = 816 }
    $a = Get-BrowserArguments $cfg 'C:\my tools\profile'
    It 'quotes a profile path with spaces' { $a.Contains('--user-data-dir="C:\my tools\profile"') | Should Be $true }
    It 'sets position and size' {
        $a.Contains('--window-position=1036,0') | Should Be $true
        $a.Contains('--window-size=500,816') | Should Be $true
    }
    It 'passes all URLs' { ([regex]::Matches($a, 'https://')).Count | Should Be 3 }
    It 'rejects a URL that is not http or https' {
        $bad = Get-ScrollbreakConfig (New-ConfigFile 'bad.json' '{"urls":["--remote-debugging-port=9222"]}')
        { Get-BrowserArguments $bad 'C:\p' } | Should Throw
    }
}

Describe 'Initialize-DataDir' {
    $old = $env:SCROLLBREAK_DATA
    $env:SCROLLBREAK_DATA = Join-Path $TestDrive 'my data'
    $dir = Initialize-DataDir
    It 'uses SCROLLBREAK_DATA' { $dir | Should Be (Join-Path $TestDrive 'my data') }
    It 'ignores itself in Git' { (Get-Content "$dir\.gitignore" -Raw).Trim() | Should Be '*' }
    It 'creates the state folders' {
        Test-Path "$dir\state\sessions" | Should Be $true
        Test-Path "$dir\state\shown" | Should Be $true
    }
    $env:SCROLLBREAK_DATA = $null
    It 'defaults to the home folder' { Get-DataDir | Should Be (Join-Path $env:USERPROFILE '.scrollbreak') }
    $env:SCROLLBREAK_DATA = $old
}

Describe 'Get-ShowDecision' {
    # token, enabled, window, front, idle seconds, already shown, expected
    $cases = @(
        @($false, $true,  'hidden',  'claude',      9,   $false, 'stop'),
        @($true,  $false, 'hidden',  'claude',      9,   $false, 'stop'),
        @($true,  $true,  'visible', 'claude',      9,   $false, 'stop'),
        @($true,  $true,  'none',    'claude',      9,   $true,  'stop'),
        @($true,  $true,  'none',    'claude',      2,   $false, 'launch'),
        @($true,  $true,  'none',    'claude',      1.9, $false, 'wait'),
        @($true,  $true,  'none',    'other',       60,  $false, 'wait'),
        @($true,  $true,  'hidden',  'claude',      2,   $false, 'show-focus'),
        @($true,  $true,  'hidden',  'claude',      2,   $true,  'show-focus'),
        @($true,  $true,  'hidden',  'claude',      1.9, $false, 'wait'),
        @($true,  $true,  'hidden',  'scrollbreak', 2,   $false, 'show-focus'),
        @($true,  $true,  'hidden',  'other',       0,   $false, 'show-nofocus')
    )
    foreach ($c in $cases) {
        It "token=$($c[0]) enabled=$($c[1]) window=$($c[2]) front=$($c[3]) idle=$($c[4]) shown=$($c[5]) -> $($c[6])" {
            Get-ShowDecision -TokenValid $c[0] -Enabled $c[1] -Window $c[2] -Front $c[3] -IdleSeconds $c[4] -AlreadyShown $c[5] |
                Should Be $c[6]
        }
    }
}

Describe 'Get-HideDecision' {
    # any working, force, window, front, idle seconds, waited seconds, expected
    $cases = @(
        @($true,  $false, 'visible', 'scrollbreak', 9,   0,   'none'),
        @($false, $false, 'hidden',  'scrollbreak', 9,   0,   'none'),
        @($false, $false, 'none',    'claude',      9,   0,   'none'),
        @($false, $false, 'visible', 'scrollbreak', 1,   0,   'switch-then-hide'),
        @($false, $false, 'visible', 'scrollbreak', 0.9, 0,   'wait'),
        @($false, $false, 'visible', 'scrollbreak', 0.9, 4.9, 'wait'),
        @($false, $false, 'visible', 'scrollbreak', 0.1, 5,   'switch-then-hide'),
        @($false, $false, 'visible', 'claude',      0,   0,   'hide'),
        @($false, $false, 'visible', 'other',       0,   0,   'hide'),
        @($true,  $true,  'visible', 'scrollbreak', 0,   0,   'switch-then-hide'),
        @($true,  $true,  'visible', 'other',       0,   0,   'hide'),
        @($true,  $true,  'none',    'other',       0,   0,   'none')
    )
    foreach ($c in $cases) {
        It "working=$($c[0]) force=$($c[1]) window=$($c[2]) front=$($c[3]) idle=$($c[4]) waited=$($c[5]) -> $($c[6])" {
            Get-HideDecision -AnyWorking $c[0] -Force $c[1] -Window $c[2] -Front $c[3] -IdleSeconds $c[4] -WaitedSeconds $c[5] | Should Be $c[6]
        }
    }
}

Describe 'Session files' {
    $state = Join-Path $TestDrive 'st'
    New-Item -ItemType Directory -Force "$state\sessions" | Out-Null
    function Set-Session([string]$Name, [string]$Line, [timespan]$Age = 0) {
        $p = "$state\sessions\$Name"
        [IO.File]::WriteAllText($p, "$Line`n")
        (Get-Item $p).LastWriteTime = (Get-Date) - $Age
    }
    BeforeEach { Remove-Item "$state\sessions\*" }

    It 'accepts the matching token' { Set-Session 's1' 'working abc'; Test-SessionToken $state 's1' 'abc' | Should Be $true }
    It 'rejects another token' { Set-Session 's1' 'working abc'; Test-SessionToken $state 's1' 'ab' | Should Be $false }
    It 'rejects a waiting session' { Set-Session 's1' 'waiting abc'; Test-SessionToken $state 's1' 'abc' | Should Be $false }
    It 'rejects a missing session' { Test-SessionToken $state 's1' 'abc' | Should Be $false }
    $long = [datetime]::MinValue
    It 'counts a session aged 29 min' { Set-Session 's1' 'working a' '00:29:00'; Test-AnyWorking $state (Get-Date) $long | Should Be $true }
    It 'ignores a session aged 31 min' { Set-Session 's1' 'working a' '00:31:00'; Test-AnyWorking $state (Get-Date) $long | Should Be $false }
    It 'ignores a session from before Claude started' { Set-Session 's1' 'working a' '00:10:00'; Test-AnyWorking $state (Get-Date) (Get-Date).AddMinutes(-5) | Should Be $false }
    It 'counts a session from after Claude started' { Set-Session 's1' 'working a' '00:04:00'; Test-AnyWorking $state (Get-Date) (Get-Date).AddMinutes(-5) | Should Be $true }
    It 'never blocks a hook from deleting a file it is reading' {
        Set-Session 's1' 'working a'
        $open = Open-SharedRead "$state\sessions\s1"
        try { { Remove-Item "$state\sessions\s1" -ErrorAction Stop } | Should Not Throw } finally { $open.Dispose() }
    }
    It 'ignores waiting sessions' { Set-Session 's1' 'waiting Bash'; Test-AnyWorking $state (Get-Date) ([datetime]::MinValue) | Should Be $false }
    It 'finds one working session among waiting ones' {
        Set-Session 's1' 'waiting Bash'; Set-Session 's2' 'working b'
        Test-AnyWorking $state (Get-Date) ([datetime]::MinValue) | Should Be $true
    }
    It 'handles a missing folder' { Test-AnyWorking (Join-Path $TestDrive 'nope') (Get-Date) ([datetime]::MinValue) | Should Be $false }
}

Describe 'Copy-Extension' {
    It 'copies the extension and replaces an old copy' {
        $data = Join-Path $TestDrive 'ext data'
        New-Item -ItemType Directory -Force "$data\extension" | Out-Null
        [IO.File]::WriteAllText("$data\extension\pause.js", 'old')
        $target = Copy-Extension "$root\extension" $data
        $target | Should Be "$data\extension"
        (Get-FileHash "$target\pause.js").Hash | Should Be (Get-FileHash "$root\extension\pause.js").Hash
        Test-Path "$target\manifest.json" | Should Be $true
    }
}

Describe 'Get-BrowserArguments extension' {
    $cfg = Get-ScrollbreakConfig "$root\config.json"
    It 'loads the extension and quotes its path' {
        (Get-BrowserArguments $cfg 'C:\p' 'C:\my tools\extension').Contains('--load-extension="C:\my tools\extension"') | Should Be $true
    }
    It 'leaves the switch out when no extension is given' {
        (Get-BrowserArguments $cfg 'C:\p').Contains('--load-extension') | Should Be $false
    }
}

Describe 'Get-NativeLibrary' {
    $data = Join-Path $TestDrive 'lib data'
    New-Item -ItemType Directory -Force $data | Out-Null
    $src = Join-Path $TestDrive 'a.cs'
    [IO.File]::WriteAllText($src, 'public static class SbProbeA { }')
    It 'compiles once and reuses the result' {
        $first = Get-NativeLibrary $src $data
        Test-Path $first | Should Be $true
        $time = (Get-Item $first).LastWriteTimeUtc
        Get-NativeLibrary $src $data | Should Be $first
        (Get-Item $first).LastWriteTimeUtc | Should Be $time
    }
    It 'compiles again when the source changes' {
        $first = Get-NativeLibrary $src $data
        [IO.File]::WriteAllText($src, 'public static class SbProbeB { }')
        Get-NativeLibrary $src $data | Should Not Be $first
    }
}

Describe 'Remembered processes' {
    $file = Join-Path $TestDrive 'mark'
    $me = Get-Process -Id $PID
    It 'returns 0 without a file' { Get-SavedProcess $file $me.ProcessName | Should Be 0 }
    It 'returns a running process' { Save-Process $file $PID; Get-SavedProcess $file $me.ProcessName | Should Be $PID }
    It 'rejects a process with another name' { Get-SavedProcess $file 'msedge' | Should Be 0 }
    It 'rejects a reused process id' { [IO.File]::WriteAllText($file, "$PID 123"); Get-SavedProcess $file $me.ProcessName | Should Be 0 }
    It 'rejects a damaged file' { [IO.File]::WriteAllText($file, 'x'); Get-SavedProcess $file $me.ProcessName | Should Be 0 }
}

Describe 'Get-HideConfig' {
    It 'uses a good config' { (Get-HideConfig (New-ConfigFile 'g.json' '{"urls":["https://a.test"],"browser":"chrome"}')).browser | Should Be 'chrome' }
    It 'falls back to the defaults when the config is broken' {
        $c = Get-HideConfig (New-ConfigFile 'b.json' '{"urls": [')
        $c.browser | Should Be 'msedge'
        $c.terminal_app | Should Be 'claude'
        $c.problem | Should Not BeNullOrEmpty
    }
}

Describe 'Shipped sites' {
    $matches_ = (Get-Content "$root\extension\manifest.json" -Raw | ConvertFrom-Json).content_scripts[0].matches
    foreach ($url in (Get-ScrollbreakConfig "$root\config.json").urls) {
        It "pauses videos on $(([uri]$url).Host)" { $matches_ -contains "https://$(([uri]$url).Host)/*" | Should Be $true }
    }
}

Describe 'Get-WindowBounds' {
    $screen = New-Object psobject -Property @{ X = 0; Y = 0; Width = 1536; Height = 816 }
    It 'centres the window when no position is set' {
        $b = Get-WindowBounds ('{"width": 1000, "height": 780}' | ConvertFrom-Json) $screen
        "$($b.x),$($b.y) $($b.width)x$($b.height)" | Should Be '268,18 1000x780'
    }
    It 'keeps a position from the config' {
        $b = Get-WindowBounds ('{"x": 1036, "y": 0, "width": 500, "height": 816}' | ConvertFrom-Json) $screen
        "$($b.x),$($b.y) $($b.width)x$($b.height)" | Should Be '1036,0 500x816'
    }
    It 'shrinks a window that does not fit' {
        $b = Get-WindowBounds ('{"width": 3000, "height": 2000}' | ConvertFrom-Json) $screen
        "$($b.x),$($b.y) $($b.width)x$($b.height)" | Should Be '0,0 1536x816'
    }
    It 'respects a taskbar at the left or top' {
        $area = New-Object psobject -Property @{ X = 60; Y = 40; Width = 1200; Height = 800 }
        $b = Get-WindowBounds ('{"width": 1000, "height": 700}' | ConvertFrom-Json) $area
        "$($b.x),$($b.y)" | Should Be '160,90'
    }
    It 'centres the shipped config' {
        $w = (Get-ScrollbreakConfig "$root\config.json").window
        $b = Get-WindowBounds $w $screen
        $b.x + $b.width / 2 | Should Be 768
        $b.width | Should Be 1000
    }
}
