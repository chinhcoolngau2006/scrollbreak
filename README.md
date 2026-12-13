# scrollbreak

Shows a browser window with TikTok, Instagram Reels and the LinkedIn feed while Claude Code works. When Claude finishes or needs you, it hides the window, pauses the videos and brings Claude back to the front.

Windows only. Works with Claude Code, in the desktop app or a terminal. Claude Chat has no hooks, so it is not supported.

## Set up

Keep this folder in a permanent place first. The hooks store its full path.

1. Build the app:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\build-app.ps1
   ```
2. Open the scrollbreak browser and sign in to the sites:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\setup.ps1
   ```
3. Back up `~/.claude/settings.json`, then merge in the `hooks` block below. Replace `C:/path/to` with the real folder.

`-ExecutionPolicy Bypass` applies to that one command. It does not change your PC's setting.

## Use it

Send Claude a prompt. If Claude is still working after 8 seconds, the window appears.

Open `scrollbreak.exe` to turn it on or off. OFF hides the window at once. ON takes effect at your next prompt. Closing the app changes nothing.

The window waits until you have not touched the mouse or keyboard for 2 seconds before it takes focus, so it does not interrupt your typing. If you are in another app, it appears without taking focus.

If you are typing in the window when Claude finishes, it waits for a 1-second pause, up to 5 seconds, before it switches back.

## Config

Edit `config.json`. Changes apply at the next prompt.

| Key | Meaning |
|-----|---------|
| `enabled` | What the app's button changes |
| `urls` | Pages to open when the browser starts |
| `browser` | `msedge` or `chrome`. Chrome needs the pause extension loaded by hand; `setup.ps1` explains how |
| `terminal_app` | Process name of the window to bring back, without `.exe`: `claude` for the desktop app, `WindowsTerminal` for Windows Terminal |
| `open_delay_seconds` | How long Claude must be working before the window appears |
| `window` | Position (`x`, `y`) and size (`width`, `height`) when the browser starts |

For other sites, also add them to `matches` in `extension/manifest.json`. Otherwise their videos keep playing while hidden.

## Hooks

```json
{
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "bash \"C:/path/to/scrollbreak/start.sh\"", "timeout": 10 }] }],
    "PostToolUse": [{ "hooks": [{ "type": "command", "command": "bash \"C:/path/to/scrollbreak/start.sh\"", "timeout": 10, "async": true }] }],
    "PostToolUseFailure": [{ "hooks": [{ "type": "command", "command": "bash \"C:/path/to/scrollbreak/start.sh\"", "timeout": 10, "async": true }] }],
    "PreToolUse": [{ "matcher": "AskUserQuestion|ExitPlanMode", "hooks": [{ "type": "command", "command": "bash \"C:/path/to/scrollbreak/stop.sh\"", "timeout": 10 }] }],
    "PermissionRequest": [{ "hooks": [{ "type": "command", "command": "bash \"C:/path/to/scrollbreak/stop.sh\"", "timeout": 10 }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "bash \"C:/path/to/scrollbreak/stop.sh\"", "timeout": 10 }] }],
    "StopFailure": [{ "hooks": [{ "type": "command", "command": "bash \"C:/path/to/scrollbreak/stop.sh\"", "timeout": 10 }] }],
    "Interrupt": [{ "hooks": [{ "type": "command", "command": "bash \"C:/path/to/scrollbreak/stop.sh\"", "timeout": 10 }] }],
    "SessionEnd": [{ "hooks": [{ "type": "command", "command": "bash \"C:/path/to/scrollbreak/stop.sh\"", "timeout": 10 }] }]
  }
}
```

`Interrupt` needs Claude Code 2.1.335 or later. Without it, pressing Esc does not hide the window.

Claude Code sends each hook a JSON object. `session_id` identifies the conversation, so scrollbreak can track several at once and hide the window only when none of them is working.

## Privacy

- Hook input contains your prompts and tool output, which can include API keys. scrollbreak reads only `session_id`, `hook_event_name` and `tool_name`. It never stores or logs the rest.
- Sign-ins live in `~/.scrollbreak/profile`, separate from your normal browser and outside this folder. Programs running under your Windows account can read it, as with any browser profile.
- scrollbreak makes no network requests of its own. The browser loads the sites you chose.
- After cloning this repository, turn on the commit guard with `git config core.hooksPath .githooks`. It blocks common key formats and sign-in data, but cannot recognize every secret.

## Known limits

- If you deny a permission, the window stays hidden until your next prompt.
- A long approved command keeps the window hidden until it finishes.
- If two tools with the same name run at once and one needs permission, the other finishing can bring the window back early.
- The browser keeps using memory while hidden.
- Videos also pause when another window fully covers this one.
- If Claude finishes within seconds of the browser's first start, the window can flash once.
- When the browser starts, it can take focus a moment after you switched to another app.
- If Claude crashes, its session can keep the window open for up to 30 minutes when another session is in use.

## Problems

Errors are written to `~/.scrollbreak/state/scrollbreak.log`.

## Remove it

1. Delete the scrollbreak entries from `hooks` in `~/.claude/settings.json`.
2. End the scrollbreak browser. It may be hidden, so sign out of Windows or use Task Manager.
3. Delete this folder and `~/.scrollbreak`. That also deletes the sign-ins.

## Tests

```powershell
powershell -ExecutionPolicy Bypass -Command "Invoke-Pester tests"
```

Run `tests/hooks.test.sh`, `tests/pause.test.sh` and `tests/guard.test.sh` in Git Bash. `tests/live.test.ps1` moves real windows, so leave the mouse and keyboard alone while it runs.
