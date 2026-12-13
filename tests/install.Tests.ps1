$root = Split-Path $PSScriptRoot -Parent
. "$root\hooks.ps1"
$app = 'C:\Users\someone\.scrollbreak\app'
$existing = "{`r`n  `"enabledPlugins`": {`r`n    `"a@b`": true`r`n  },`r`n  `"note`": `"caf$([char]0xE9) <x> & 'y'`"`r`n}`r`n"

Describe 'Add-ScrollbreakHooks' {
    It 'adds all nine events to an empty file' {
        $hooks = (Add-ScrollbreakHooks '{}' $app | ConvertFrom-Json).hooks
        (@($hooks.PSObject.Properties.Name) | Sort-Object) -join ' ' |
            Should Be 'Interrupt PermissionRequest PostToolUse PostToolUseFailure PreToolUse SessionEnd Stop StopFailure UserPromptSubmit'
    }
    It 'starts and stops with the right scripts' {
        $hooks = (Add-ScrollbreakHooks '{}' $app | ConvertFrom-Json).hooks
        $hooks.UserPromptSubmit[0].hooks[0].command | Should Be 'bash "C:/Users/someone/.scrollbreak/app/start.sh"'
        $hooks.Stop[0].hooks[0].command | Should Be 'bash "C:/Users/someone/.scrollbreak/app/stop.sh"'
        $hooks.PreToolUse[0].matcher | Should Be 'AskUserQuestion|ExitPlanMode'
        $hooks.PreToolUse[0].hooks[0].command | Should Match 'stop\.sh'
        $hooks.PostToolUse[0].hooks[0].async | Should Be $true
        $hooks.Stop[0].hooks[0].async | Should Be $null
        $hooks.Stop[0].hooks[0].timeout | Should Be 10
    }
    It 'keeps every other setting' {
        $new = Add-ScrollbreakHooks $existing $app | ConvertFrom-Json
        $new.enabledPlugins.'a@b' | Should Be $true
        $new.note | Should BeExactly "caf$([char]0xE9) <x> & 'y'"
    }
    It 'can be undone exactly' {
        Remove-ScrollbreakHooks (Add-ScrollbreakHooks $existing $app) $app | Should BeExactly $existing
        Remove-ScrollbreakHooks (Add-ScrollbreakHooks '{}' $app) $app | Should BeExactly '{}'
    }
    It 'changes nothing when run twice' {
        $once = Add-ScrollbreakHooks $existing $app
        Add-ScrollbreakHooks $once $app | Should BeExactly $once
    }
    It 'refuses to touch hooks made by someone else' {
        { Add-ScrollbreakHooks '{"hooks": {"Stop": []}}' $app } | Should Throw
    }
    It 'is not confused by the word hooks elsewhere' {
        (Add-ScrollbreakHooks '{"note": "\"hooks\": {}", "x": {"hooks": 1}}' $app | ConvertFrom-Json).x.hooks | Should Be 1
    }
    It 'refuses broken JSON' { { Add-ScrollbreakHooks '{"a": ' $app } | Should Throw }
}

Describe 'Update-Settings' {
    It 'backs up, writes UTF-8 without a marker, and keeps the rest' {
        $p = Join-Path $TestDrive 'settings.json'
        [IO.File]::WriteAllText($p, $existing)
        $backup = Update-Settings $p { param($text) Add-ScrollbreakHooks $text $app }
        [IO.File]::ReadAllText($backup) | Should BeExactly $existing
        [IO.File]::ReadAllBytes($p)[0] | Should Be 123
        [IO.File]::ReadAllText($p) | Should BeExactly (Add-ScrollbreakHooks $existing $app)
    }
    It 'makes no backup when nothing changes' {
        $p = Join-Path $TestDrive 'same.json'
        [IO.File]::WriteAllText($p, '{}')
        Update-Settings $p { param($text) $text } | Should BeNullOrEmpty
    }
    It 'leaves the file alone when the change fails' {
        $p = Join-Path $TestDrive 'bad.json'
        [IO.File]::WriteAllText($p, '{"hooks": {"Stop": []}}')
        { Update-Settings $p { param($text) Add-ScrollbreakHooks $text $app } } | Should Throw
        [IO.File]::ReadAllText($p) | Should BeExactly '{"hooks": {"Stop": []}}'
    }
    It 'creates a missing file' {
        $p = Join-Path $TestDrive 'new.json'
        Update-Settings $p { param($text) Add-ScrollbreakHooks $text $app } | Should BeNullOrEmpty
        ([IO.File]::ReadAllText($p) | ConvertFrom-Json).hooks.Stop.Count | Should Be 1
    }
}
