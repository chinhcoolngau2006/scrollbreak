# scrollbreak

Shows a browser window with TikTok, Instagram Reels and YouTube Shorts while Claude Code works. Hides it, pauses the videos and brings Claude back to the front when Claude finishes.

**Status: skeleton.** `start.sh` and `stop.sh` are empty and no hooks are installed. Nothing runs yet.

## Files

| File | Purpose |
|------|---------|
| `config.json` | Your settings |
| `start.sh` | Will run when Claude starts working (`UserPromptSubmit`) |
| `stop.sh` | Will run when Claude finishes (`Stop`) |

## Config

| Key | Meaning |
|-----|---------|
| `enabled` | `false` turns scrollbreak off everywhere |
| `urls` | Pages to open |
| `browser` | `msedge` or `chrome` |
| `terminal_app` | Process name of the window to bring back, without `.exe`. `claude` is the Claude desktop app; use `WindowsTerminal` for Windows Terminal |
| `open_delay_seconds` | How long Claude must be working before the window appears, so short replies do not trigger it |
| `window` | Browser window position (`x`, `y`) and size (`width`, `height`) in pixels |

The default window is a tall strip on the right edge of a 1536x864 screen.

## How the hooks work

Claude Code starts the hook command and writes one JSON object to its stdin. Example for `UserPromptSubmit`:

```json
{
  "session_id": "abc123",
  "transcript_path": "C:\\Users\\you\\.claude\\projects\\...\\abc123.jsonl",
  "cwd": "C:\\code\\my-app",
  "hook_event_name": "UserPromptSubmit",
  "prompt": "fix the login bug"
}
```

`session_id` is the same for both events in one conversation and different between conversations. The scripts will use it to track which sessions are still working.

## Hook settings (not installed yet)

Merge this `hooks` key into `~/.claude/settings.json`, keeping the keys already there. Replace `C:/path/to` with the real folder.

```json
{
  "hooks": {
    "UserPromptSubmit": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "bash \"C:/path/to/scrollbreak/start.sh\"",
            "timeout": 10
          }
        ]
      }
    ],
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "bash \"C:/path/to/scrollbreak/stop.sh\"",
            "timeout": 10
          }
        ]
      }
    ]
  }
}
```

## Rules for the scripts

- Print nothing from `start.sh`. Claude Code adds its stdout to Claude's context.
- Never exit with code 2. It blocks the prompt in `UserPromptSubmit` and makes Claude keep working in `Stop`.
- Redirect the output of any background process, or the hook can hang for several seconds.

## Known limits

- Hooks belong to Claude Code. Claude Chat (claude.ai) does not run them.

## Decisions so far

- Version 1 covers Claude Code only.
- scrollbreak uses its own Edge profile, so it never touches your normal tabs. You sign in to TikTok and Instagram once in that profile.
- The window also hides when Claude asks for permission, when you interrupt Claude, and when an API error ends the turn.
- With several sessions running, the window stays open until none of them is working.
- The window is hidden, not closed, so you keep your place. Videos must be paused explicitly: in a test, a hidden YouTube Short kept playing.
- After you approve a permission, the window comes back once the approved tool finishes (`PostToolUse`) and the delay has passed.
- Focus is only taken when it is safe: the window takes focus if Claude is in front, and Claude is brought back if the scrollbreak window is in front. Other apps are left alone.
- It runs for every Claude Code session on the PC.

## Focus test (Windows 11, Claude desktop app)

`SetForegroundWindow` alone failed to bring Claude back. `SwitchToThisWindow` and `WScript.Shell.AppActivate` each worked in 10 of 10 switches (5 each way) from separate processes.
