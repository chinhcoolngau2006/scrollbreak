# Adds scrollbreak to Claude Code's settings as text, so every other setting keeps its exact form.

function Get-HooksText([string]$AppDir) {
    $folder = $AppDir.Replace('\', '/')
    $line = {
        param([string]$Event, [string]$Script, [string]$Matcher, [bool]$Async)
        $match = if ($Matcher) { "`"matcher`": `"$Matcher`", " }
        $wait = if ($Async) { ', "async": true' }
        "    `"$Event`": [{ $match`"hooks`": [{ `"type`": `"command`", `"command`": `"bash \`"$folder/$Script\`"`", `"timeout`": 10$wait }] }]"
    }
    $lines = @(
        & $line 'UserPromptSubmit' 'start.sh'
        & $line 'PostToolUse' 'start.sh' '' $true
        & $line 'PostToolUseFailure' 'start.sh' '' $true
        & $line 'PreToolUse' 'stop.sh' 'AskUserQuestion|ExitPlanMode'
        foreach ($event_ in 'PermissionRequest', 'Stop', 'StopFailure', 'Interrupt', 'SessionEnd') { & $line $event_ 'stop.sh' }
    )
    "`n  `"hooks`": {`n$($lines -join ",`n")`n  }"
}

function Add-ScrollbreakHooks([string]$Text, [string]$AppDir) {
    $settings = $Text | ConvertFrom-Json -ErrorAction Stop
    $block = Get-HooksText $AppDir
    if ($Text.Contains($block)) { return $Text }
    if ($settings.PSObject.Properties['hooks']) {
        throw 'Your Claude settings already contain other hooks. Merge the block from the README by hand.'
    }
    $comma = if (@($settings.PSObject.Properties).Count) { ',' }
    $Text.Insert($Text.IndexOf('{') + 1, "$block$comma")
}

function Remove-ScrollbreakHooks([string]$Text, [string]$AppDir) {
    $block = Get-HooksText $AppDir
    if ($Text.Contains("$block,")) { $Text.Replace("$block,", '') } else { $Text.Replace($block, '') }
}

# Returns the path of the backup, or nothing when no backup was needed.
function Update-Settings([string]$Path, [scriptblock]$Change) {
    $old = if (Test-Path -LiteralPath $Path) { [IO.File]::ReadAllText($Path) }
    $new = & $Change $(if ($old) { $old } else { '{}' })
    if ($new -ceq $old) { return }
    [void]($new | ConvertFrom-Json -ErrorAction Stop)
    if ($null -ne $old) {
        $backup = "$Path.before-scrollbreak-$(Get-Date -Format yyyyMMdd-HHmmss).bak"
        Copy-Item -LiteralPath $Path -Destination $backup
        $backup
    }
    [IO.File]::WriteAllText($Path, $new)
}
