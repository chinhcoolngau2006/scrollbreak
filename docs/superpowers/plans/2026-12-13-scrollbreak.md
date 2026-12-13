# scrollbreak Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show a short-video window while Claude Code works, and hide it, pause it and return to Claude when Claude finishes or needs the user.

**Architecture:** Claude Code hooks run two thin Bash scripts that record each session's state in a small file and start a background PowerShell script. That script makes every window decision through pure functions and acts through a small C# wrapper. An Edge extension in a separate profile pauses videos when their page is hidden.

**Tech Stack:** Git Bash, Windows PowerShell 5.1, C# through `Add-Type`, Manifest V3 extension, Pester 3.4 (already installed). No Node, Python or jq.

**Spec:** `docs/superpowers/specs/2026-12-13-scrollbreak-design.md`

## Global Constraints

- Hook scripts print nothing to stdout or stderr and always exit 0.
- Background processes are started with stdin, stdout and stderr redirected.
- Only windows owned by the scrollbreak profile's browser process are shown or hidden. Only the `terminal_app` window is brought forward.
- Switch focus with `SwitchToThisWindow`. `SetForegroundWindow` failed in testing.
- `open_delay_seconds` defaults to 8. Idle time before taking focus: 2 seconds. Stale session age: 3 hours.
- PowerShell scripts start with `powershell.exe -NoProfile -ExecutionPolicy Bypass -File`. This applies to that one process; the PC's policy is not changed.
- Private data lives in `~/.scrollbreak/` (`state/`, `profile/`), never in the project. `SCROLLBREAK_DATA` overrides the location; tests always set it. Whichever script creates the folder also writes a `.gitignore` containing `*` into it.
- All commits go to scrollbreak's own repository. The user's home folder is itself a Git repository: never run `git add` outside `scrollbreak/`.
- The user types all passwords. `~/.claude/settings.json` changes only in Task 6, with the user's approval.
- Hook input contains prompts and tool output, which can hold API keys. Never log it, store it or pass it on. Only `session_id`, `hook_event_name` and `tool_name` are used.
- The `.githooks/pre-commit` guard stays on. Never commit with `--no-verify`. Never print the contents of `~/.claude/settings.json`.

## Review Focus

1. The user is typing their next prompt in Claude when the window is due: wait until 2 seconds idle (Task 3).
2. The first launch is due while another app is in front: wait, do not launch (Task 3).
3. The project folder path contains spaces: hooks and the profile still work (Tasks 1 and 2).
4. A prompt or tool input contains the text `"session_id"`: the real session is used (Task 2).
5. Hook input is empty or malformed, or `config.json` is broken: exit 0, print nothing, log it (Tasks 2 and 3).

## Files

| File | Responsibility |
|------|----------------|
| `extension/manifest.json`, `extension/pause.js` | Pause and resume videos |
| `core.ps1` | Config, browser arguments, session reading, decisions. No side effects |
| `native.cs` | Windows API wrapper |
| `setup.ps1` | Open the profile once for sign-in and extension install |
| `lib.sh` | Shared Bash helpers |
| `start.sh`, `stop.sh` | Hook entry points |
| `window.ps1` | Delay, locking, launch, show, hide |
| `app/ScrollbreakApp.cs`, `build-app.ps1` | The on/off app and its build |
| `tests/` | `pause.test.html`, `core.Tests.ps1`, `hooks.test.sh` |

---

### Task 1: Extension and setup

**Files:**
- Create: `.gitignore`, `.gitattributes`, `extension/manifest.json`, `extension/pause.js`, `core.ps1`, `setup.ps1`
- Test: `tests/pause.test.html`, `tests/core.Tests.ps1`

**Interfaces:**
- Produces: `scrollbreakAttach(doc)` in `pause.js`
- Produces in `core.ps1`:
  - `Get-ScrollbreakConfig([string]$Path)` returns an object with `enabled`, `urls`, `browser`, `terminal_app`, `open_delay_seconds`, `window`. Throws on invalid JSON or empty `urls`.
  - `Get-BrowserPath([string]$Browser)` returns the exe path from the `App Paths` registry key. Accepts only `msedge` or `chrome`; throws otherwise.
  - `Get-BrowserArguments($Config, [string]$ProfileDir)` returns one argument string.

- [ ] **Step 1: Create the repository.** Run `git init` inside `scrollbreak/`. `.gitignore` holds `state/` and `profile/`. `.gitattributes` holds `*.sh text eol=lf`, because CRLF breaks Bash scripts. Check: `git rev-parse --show-toplevel` ends in `/scrollbreak`. Commit the existing files and docs.

- [ ] **Step 2: Write the failing extension tests** in `tests/pause.test.html`. Use a fake `doc` (an `EventTarget` with `hidden` and `querySelectorAll`) and fake videos (`paused`, `isConnected`, `play()` returning a promise, `pause()`). Write `PASS` or `FAIL: <name>` into `<pre id="result">`.

| Test | Assertion |
|------|-----------|
| hiding pauses a playing video | `v.paused === true` |
| showing resumes a video it paused | `v.paused === false` |
| showing leaves a user-paused video alone | `v.paused === true` |
| a `play` event while hidden is stopped | `v.paused === true` |
| A paused on hide, B tries to play while hidden, then shown | `a.paused === true`, `b.paused === false` |
| a removed video is not resumed | `play()` was not called |

- [ ] **Step 3: Run them and see them fail**

```bash
"/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe" --headless --user-data-dir="$(cygpath -w "$(mktemp -d)")" --virtual-time-budget=3000 --dump-dom "file:///$(cygpath -m "$PWD")/tests/pause.test.html" | grep -E 'PASS|FAIL'
```
Expected: `FAIL`

- [ ] **Step 4: Implement the extension.** `pause.js` listens for `visibilitychange`, and for `play` in the capture phase because media events do not bubble. A play attempt while hidden replaces the list of videos to resume, so two never play together. Attach automatically only when `chrome.runtime.id` exists. Manifest: version 3, `run_at: document_start`, no permissions, matches exactly `https://www.tiktok.com/*`, `https://www.instagram.com/*`, `https://www.youtube.com/*`.

- [ ] **Step 5: Run Step 3 again.** Expected: `PASS`

- [ ] **Step 6: Write the failing config tests** in `tests/core.Tests.ps1` (Pester 3.4 syntax, `Should Be`).

```powershell
It 'defaults the delay to 8'         { (Get-ScrollbreakConfig $noDelay).open_delay_seconds | Should Be 8 }
It 'throws on broken JSON'           { { Get-ScrollbreakConfig $broken } | Should Throw }
It 'rejects an unknown browser'      { { Get-BrowserPath 'calc' } | Should Throw }
It 'quotes a profile path with spaces' {
  Get-BrowserArguments $cfg 'C:\my tools\profile' | Should Match ([regex]::Escape('--user-data-dir="C:\my tools\profile"')) }
It 'sets position, size and all URLs' {
  $a = Get-BrowserArguments $cfg 'C:\p'
  $a | Should Match '--window-position=1036,0'
  $a | Should Match '--window-size=500,816'
  ([regex]::Matches($a, 'https://')).Count | Should Be 3 }
```

- [ ] **Step 7: Run, implement `core.ps1`, run again**

```bash
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Invoke-Pester tests/core.Tests.ps1 -EnableExit"
```
Expected: failures first, then `Failed: 0`. Arguments also include `--no-first-run`, `--no-default-browser-check` and `--new-window`.

- [ ] **Step 8: Implement `setup.ps1`.** It opens the browser with the scrollbreak profile at the configured URLs plus `edge://extensions` (`chrome://extensions` for Chrome), and prints the extension folder path and three steps: turn on Developer mode, choose Load unpacked, sign in to the sites.

- [ ] **Step 9: Check with the user on all three sites.** The user runs setup, signs in and loads the extension. For each site: play a video, minimize the window for 5 seconds, restore it. Expected: silence while minimized, then the same video resumes. **If any site fails, stop and tell the user before Task 2.**

- [ ] **Step 10: Commit** `add pause extension and setup`

---

### Task 2: Hook scripts

**Files:**
- Create: `lib.sh`
- Modify: `start.sh`, `stop.sh` (both empty now)
- Test: `tests/hooks.test.sh`

**Interfaces:**
- Produces `state/sessions/<session_id>`, one line: `working <token>` or `waiting <tool_name>`
- Produces `state/shown/<session_id>`: deleted by `start.sh` on each prompt, created by Task 4 after showing
- Calls `window.ps1 -Action show -Session <id> -Token <token>` and `window.ps1 -Action hide`
- `lib.sh`: `sb_field <name>` prints the first match of a string field in `$SB_INPUT`; `sb_write <id> <line>` writes to `state/` and then moves into place; `sb_window <args...>` starts `window.ps1` in the background

- [ ] **Step 1: Write the failing tests.** Each test copies the scripts into a temp folder named `scroll break test` (with spaces) beside a stub `window.ps1` that appends its arguments to `calls.log`. Every test also asserts exit code 0 and empty output.

| Input | Expected |
|-------|----------|
| `UserPromptSubmit`, session `s1` | file is `working <token>`; one `show` call with `s1` and that token; `shown/s1` removed |
| second `UserPromptSubmit` for `s1` | token differs from the first |
| `PermissionRequest`, tool `Bash`, `s1` working | file is `waiting Bash`; one `hide` call |
| `PreToolUse`, tool `AskUserQuestion`, `s1` working | file is `waiting AskUserQuestion`; one `hide` call |
| `PermissionRequest`, no file for `s1` | no file created |
| `PostToolUse` `Bash` after `waiting Bash` | `working` with a new token; one `show` call |
| `PostToolUse` `Read` after `waiting Bash` | file unchanged; no call |
| `PostToolUse` while working | same token, newer file time; no call |
| `PostToolUse` after `Stop` | no file; no `show` call |
| `Stop`, `StopFailure`, `Interrupt`, `SessionEnd` | file removed; one `hide` call |
| `Stop` for `s1` while `s2` works | `s2` file untouched |
| prompt text contains `"session_id":"evil"` (escaped) | uses `s1` |
| `tool_input` holds a real `session_id` key set to `evil` | uses `s1` |
| `session_id` is `../../x` | nothing written |
| empty input; input `not json` | nothing written; no call |
| prompt and tool input contain a fake API key | the key appears in no file under `state/` and not in `calls.log` |

- [ ] **Step 2: Run and see them fail.** `bash tests/hooks.test.sh`. Expected: `FAIL` lines and a non-zero exit.

- [ ] **Step 3: Implement.** Session ids must match `^[A-Za-z0-9_-]+$`. Read all of stdin before anything else. Refresh file times with `touch -c`, so a deleted session is never recreated.

- [ ] **Step 4: Run again.** Expected: `0 failed`

- [ ] **Step 5: Commit** `add hook scripts`

---

### Task 3: Decisions

**Files:**
- Modify: `core.ps1`
- Test: `tests/core.Tests.ps1`

**Interfaces:**
- `Test-SessionToken([string]$StateDir, [string]$Session, [string]$Token)` returns bool
- `Test-AnyWorking([string]$StateDir, [datetime]$Now)` returns bool
- `Get-ShowDecision -TokenValid <bool> -Enabled <bool> -Window <none|hidden|visible> -Front <claude|scrollbreak|other> -IdleSeconds <double> -AlreadyShown <bool>` returns `stop`, `wait`, `launch`, `show-focus` or `show-nofocus`
- `Get-HideDecision -AnyWorking <bool> -Window <...> -Front <...>` returns `none`, `hide` or `switch-then-hide`. `-Force <bool>` ignores working sessions

- [ ] **Step 1: Write the failing tests.** Rules are checked top to bottom; `-` means any value.

| Token | Enabled | Window | Front | Idle | Shown | Decision |
|---|---|---|---|---|---|---|
| no | - | - | - | - | - | `stop` |
| yes | no | - | - | - | - | `stop` |
| yes | yes | visible | - | - | - | `stop` |
| yes | yes | none | - | - | yes | `stop` (user closed it) |
| yes | yes | none | claude | 2 | no | `launch` |
| yes | yes | none | claude | 1.9 | no | `wait` |
| yes | yes | none | other | 60 | no | `wait` |
| yes | yes | hidden | claude | 2 | - | `show-focus` |
| yes | yes | hidden | claude | 1.9 | - | `wait` |
| yes | yes | hidden | scrollbreak | 2 | - | `show-focus` |
| yes | yes | hidden | other | 0 | - | `show-nofocus` |

| Any working | Window | Front | Decision |
|---|---|---|---|
| yes | visible | - | `none` |
| no | hidden or none | - | `none` |
| no | visible | scrollbreak | `switch-then-hide` |
| no | visible | claude or other | `hide` |
| yes, with force | visible | scrollbreak | `switch-then-hide` |
| yes, with force | visible | other | `hide` |

Session tests: matching token is true; wrong token, `waiting` and a missing file are false. `Test-AnyWorking` is true for a `working` file aged 2 h 59 min, and false for one aged 3 h 1 min, for only `waiting` files, and for a missing folder.

- [ ] **Step 2: Run the Pester command from Task 1, Step 7.** Expected: new tests fail.
- [ ] **Step 3: Implement the four functions.**
- [ ] **Step 4: Run again.** Expected: `Failed: 0`
- [ ] **Step 5: Commit** `add window decisions`

---

### Task 4: Window control

**Files:**
- Create: `native.cs`, `window.ps1`

**Interfaces:**
- Consumes: everything in `core.ps1`, and the state files from Task 2
- `native.cs`, class `ScrollbreakNative`: `IntPtr FindWindow(uint pid)` (top-level, titled, class `Chrome_WidgetWin_1`, hidden windows included), `bool IsVisible(IntPtr)`, `IntPtr Front()`, `void Show(IntPtr, int)`, `void Switch(IntPtr)`, `double IdleSeconds()`
- `window.ps1 -Action <show|hide> [-Session <id>] [-Token <token>] [-Force]`

- [ ] **Step 1: Implement `native.cs`.** `Switch` calls `SwitchToThisWindow(h, true)`. `IdleSeconds` uses `GetLastInputInfo`.

- [ ] **Step 2: Implement `window.ps1`.**
  - Find the browser process by exe name, the profile path in its command line and no `--type=`. This still works when Edge hands a launch to a process that is already running.
  - `show`: sleep for the delay, then loop: take the named mutex `Local\scrollbreak`, gather facts, call `Get-ShowDecision`, act, release. On `wait`, sleep 500 ms and repeat. After showing or launching, create `state/shown/<session>`.
  - `hide`: take the same mutex, call `Get-HideDecision`, act. The mutex prevents a launch from finishing after a hide.
  - Window codes: hide `0`, show without focus `8`, show before switching `5`.
  - Wrap everything in `try/catch`. Append errors to `state/scrollbreak.log` with a timestamp and exit 0.

- [ ] **Step 3: Live test without hooks.** Tell the user first, because windows will move. Pipe sample JSON into the real scripts and check exact window handles.

| Do | Expect |
|----|--------|
| start, wait 12 s with Claude in front and no typing | window visible and in front |
| stop | hidden within 3 s, Claude in front |
| start, stop after 3 s, wait 10 s | window never appears |
| start with Notepad in front and the window already created | window visible, Notepad still in front |
| start `s1` and `s2`, stop `s1` | still visible; hidden after stopping `s2` |
| close the window by hand, then permission and approval | stays closed; next prompt opens it |
| `"enabled": false`, start | nothing appears |
| broken `config.json`, start | nothing appears; error in the log |

- [ ] **Step 4: Run all three test files again.** Expected: all pass.
- [ ] **Step 5: Commit** `add window control`

---

### Task 5: On/off app

**Files:**
- Create: `app/ScrollbreakApp.cs`, `build-app.ps1`
- Modify: `.gitignore` (add `scrollbreak.exe`)
- Test: `tests/app.Tests.ps1`

**Interfaces:**
- Consumes: `window.ps1 -Action hide -Force`
- `ScrollbreakApp.ConfigFile`: `static bool IsEnabled(string path)`, `static void SetEnabled(string path, bool value)`
- `build-app.ps1` compiles `scrollbreak.exe` as a windowed program into the project folder

- [ ] **Step 1: Write the failing tests.**

| Test | Assertion |
|------|-----------|
| reads `true` and `false` | `IsEnabled` matches |
| flips the value | only `true` or `false` changes; every other byte is identical |
| flips twice | file equals the original |
| `enabled` is missing | `IsEnabled` is true; `SetEnabled` adds it and the JSON still parses |
| broken JSON | `SetEnabled` throws and the file is unchanged |

- [ ] **Step 2: Run with Pester.** Expected: fail.
- [ ] **Step 3: Implement.** One fixed-size window with one button: green `ON` or grey `OFF`. Reread the file when the window gains focus. On OFF, run `window.ps1 -Action hide -Force` with no console window. On an error, show the message and keep the old state.
- [ ] **Step 4: Run again.** Expected: `Failed: 0`
- [ ] **Step 5: Live test.** Build, open, click OFF with the window showing: it hides. Click ON: the next start shows it again.
- [ ] **Step 6: Commit** `add on/off app`

---

### Task 6: Install the hooks

**Files:**
- Modify: `README.md`, then `~/.claude/settings.json` with approval

- [ ] **Step 1: Confirm the folder's final path with the user.** Hooks store an absolute path, so the folder must not move or be deleted afterwards.

- [ ] **Step 2: Update `README.md`**: setup steps, the hook JSON below, how to turn it off and how to uninstall. Remove the "skeleton" status.

| Event | Matcher | Script | Options |
|-------|---------|--------|---------|
| `UserPromptSubmit` | none | `start.sh` | `timeout: 10` |
| `PostToolUse`, `PostToolUseFailure` | none | `start.sh` | `timeout: 10`, `async: true` |
| `PreToolUse` | `AskUserQuestion\|ExitPlanMode` | `stop.sh` | `timeout: 10` |
| `PermissionRequest`, `Stop`, `StopFailure`, `Interrupt`, `SessionEnd` | none | `stop.sh` | `timeout: 10` |

- [ ] **Step 3: Show the user the exact change and ask for approval.** Then back up `settings.json` beside itself with a dated name, merge only the `hooks` key, and check that `enabledPlugins` and `extraKnownMarketplaces` are unchanged.

- [ ] **Step 4: Check in a real Claude Code session** against every line of "Done when" in the spec, plus: Claude asks a question; Esc mid-reply; no console window flashes. `Interrupt` needs Claude Code 2.1.335 or later. If the installed version is older, leave that event out and document that Esc does not hide the window.

- [ ] **Step 5: Commit** `document installation`
