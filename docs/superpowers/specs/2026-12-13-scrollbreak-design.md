# scrollbreak design

Status: approved 2026-12-13. Two rules marked **(added while planning)** came after that approval. Items marked **(my call)** were chosen by Claude, not by you.

## Intent

Fill the time while Claude Code works with short videos, and stop the moment Claude needs you, so waiting never turns into ignoring Claude.

**Goals**
- Show a TikTok, Instagram Reels and the LinkedIn feed window while Claude works.
- Hide it, pause the videos and return to Claude when Claude finishes or needs you.

**Not in version 1:** Claude Chat, Windows Terminal testing, macOS and Linux.

**Must never happen**
- Keystrokes meant for another app land in a video site or in Claude.
- scrollbreak touches your normal browser windows or tabs.
- A scrollbreak error blocks a prompt, slows Claude noticeably or keeps Claude running.

## Approaches considered

| Approach | Trade-off |
|----------|-----------|
| **A. Edge extension pauses videos (picked by you)** | No open port. Needs one manual install. |
| B. Edge debugging port | Nothing to install, but any local program could control the signed-in profile. |
| C. Always-running helper | Fastest, but the most code and one more thing that can crash. |

## What happens when

| Claude Code event | Script | Result |
|-------------------|--------|--------|
| `UserPromptSubmit` | `start.sh` | Session is marked working. Window appears after 3 seconds if it is still working. |
| `PermissionRequest` | `stop.sh` | Session is marked waiting. |
| `PreToolUse`, only for `AskUserQuestion` and `ExitPlanMode` | `stop.sh` | **(added while planning)** Claude is asking you a question or showing a plan. Session is marked waiting. |
| `PostToolUse`, `PostToolUseFailure` | `start.sh` | If the session was waiting on that tool, it is marked working again and the 8 seconds restart. Otherwise nothing happens. |
| `Stop`, `StopFailure`, `Interrupt`, `SessionEnd` | `stop.sh` | Session mark is removed. |

After every `stop.sh` run, the window hides if no session is marked working.

## Parts

- **`start.sh` and `stop.sh`**: read the JSON, update the session mark, start the window script in the background and exit. They print nothing and always exit 0.
- **`window.ps1`**: the only part that touches windows. It shows, hides, launches and switches focus. It uses `SwitchToThisWindow`, which passed 10 of 10 test switches.
- **`extension/`**: pauses videos when their page becomes hidden and resumes the ones it paused when the page is visible again. It also stops videos that try to start while hidden. It runs only on the three sites.
- **`setup.ps1`**: opens the scrollbreak window once so you can sign in and load the extension.
- **`scrollbreak.exe`**: a small window with one button that turns scrollbreak on or off.
- **`~/.scrollbreak/`**: private data, kept outside the project. `state/` has one small file per session, named after `session_id`. `profile/` is the separate Edge profile with your sign-ins. The folder ignores itself in Git, because the home folder is a Git repository.

## Rules

**Delay.** Each start writes a new random token into the session file. The background script waits `open_delay_seconds`, then shows the window only if the same token is still there. A reply that ended or restarted during the wait shows nothing.

**Focus**

| In front | When showing | When hiding |
|----------|--------------|-------------|
| Claude | Window appears and takes focus | Window hides |
| scrollbreak | Nothing changes | Window hides and Claude comes forward |
| Any other app | Window appears without taking focus | Window hides, focus stays where it is |

**Typing.** **(added while planning)** The window never takes focus until the keyboard and mouse have been idle for 2 seconds. Its very first launch also waits until Claude is in front, because a starting browser always takes focus.

**Several sessions.** The window stays up while at least one session is working. **(my call)** A permission request follows the same rule: if another session is still working, the window stays.

**Typing when Claude finishes.** **(added after review)** If you are using the window, it waits for a 1-second pause, up to 5 seconds, before it switches to Claude, so the rest of your typing does not land there. The off button does not wait.

**Setup.** **(added after review)** While `setup.ps1` is open, hooks leave the window alone, so it never vanishes during sign-in.

**Broken config.** **(added after review)** Hiding still works when `config.json` is broken.

**On/off app.** One button shows ON or OFF and flips `"enabled"` in `config.json`. Turning it off hides the window at once, even while Claude is working. Turning it on takes effect at the next prompt. Closing the app changes nothing. It is built on your PC with the compiler included in Windows, so nothing is downloaded.

**Privacy.** Hook input can contain API keys, because it includes prompts and tool output. scrollbreak reads three fields from it (`session_id`, `hook_event_name`, `tool_name`) and never stores or logs the rest. It makes no network requests of its own. A commit guard blocks secrets and sign-in data.

**You close the window yourself.** **(my call)** It stays closed until the next prompt, then opens again with three fresh tabs.

**Crashed sessions.** **(changed after review)** Session files older than 30 minutes, or older than the running Claude app, are ignored.

**Errors.** **(my call)** Problems go to `state/scrollbreak.log`. Claude is never interrupted.

## Known limits

- If you deny a permission, the window stays hidden until your next prompt.
- If two tools with the same name run at once and one needs permission, the other finishing can bring the window back early.
- A long approved command keeps the window hidden until it finishes.
- Edge keeps using memory while hidden.
- Videos also pause if another window fully covers this one.
- If you change `urls` to other sites, the extension must be given those sites too.

## Build order

1. Extension. Test pausing on all three sites first, because only YouTube pausing has been tested, and by a different method.
2. `window.ps1`, then `start.sh` and `stop.sh`, with tests that feed sample JSON to the scripts.
3. `setup.ps1` and your sign-ins. You type all passwords yourself.
4. Hooks in `~/.claude/settings.json`, last. This needs the folder's final path, a backup of the file and your approval, because it affects every session.

## Done when

- An 8-second-plus reply shows the window, and the end of the reply hides it and returns to Claude.
- A shorter reply shows nothing.
- A permission request hides the window, and approving it brings the window back.
- Typing in another app is never interrupted.
- No sound plays while the window is hidden, on all three sites.
- With two sessions working, the window hides only after both stop.
- The app button turns scrollbreak off and on, and off hides a visible window at once.
