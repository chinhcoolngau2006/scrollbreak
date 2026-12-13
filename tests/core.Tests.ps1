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
