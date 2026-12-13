$root = Split-Path $PSScriptRoot -Parent
Add-Type -Path "$root\app\ScrollbreakApp.cs" -ReferencedAssemblies System.Windows.Forms, System.Drawing

function New-File([string]$Text) {
    $p = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '.json')
    [IO.File]::WriteAllText($p, $Text); $p
}

Describe 'ConfigFile' {
    $shipped = [IO.File]::ReadAllText("$root\config.json")
    It 'reads true' { [ConfigFile]::IsEnabled((New-File '{"enabled": true}')) | Should Be $true }
    It 'reads false' { [ConfigFile]::IsEnabled((New-File '{"enabled":false}')) | Should Be $false }
    It 'changes only the value' {
        $p = New-File $shipped
        [ConfigFile]::SetEnabled($p, $false)
        [IO.File]::ReadAllText($p) | Should BeExactly $shipped.Replace('"enabled": true', '"enabled": false')
        [ConfigFile]::IsEnabled($p) | Should Be $false
    }
    It 'restores the original after two flips' {
        $p = New-File $shipped
        [ConfigFile]::SetEnabled($p, $false); [ConfigFile]::SetEnabled($p, $true)
        [IO.File]::ReadAllText($p) | Should BeExactly $shipped
    }
    It 'treats a missing value as on' { [ConfigFile]::IsEnabled((New-File '{"urls": ["https://a.test"]}')) | Should Be $true }
    It 'adds a missing value and keeps valid JSON' {
        $p = New-File '{"urls": ["https://a.test"]}'
        [ConfigFile]::SetEnabled($p, $false)
        $c = [IO.File]::ReadAllText($p) | ConvertFrom-Json
        $c.enabled | Should Be $false
        $c.urls[0] | Should Be 'https://a.test'
    }
    It 'ignores the word enabled inside a text value' {
        $p = New-File '{"note": "\"enabled\": true", "enabled": false}'
        [ConfigFile]::IsEnabled($p) | Should Be $false
    }
    It 'refuses broken JSON and leaves the file alone' {
        $p = New-File '{"enabled": true, "urls": ['
        { [ConfigFile]::SetEnabled($p, $false) } | Should Throw
        [IO.File]::ReadAllText($p) | Should BeExactly '{"enabled": true, "urls": ['
    }
}
