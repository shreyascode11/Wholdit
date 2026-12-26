# Safety

Wholdit closes other people's apps. One lost document costs more trust than a hundred successful ejects can earn. Every rule here needs a test.

## The ladder

Always start at the lowest step that could work.

| Step | Action | Needs |
|---|---|---|
| 0 | Wait and retry | Nothing |
| 1 | Show the user the window to close | A click |
| 2 | Ask the app to quit: `NSRunningApplication.terminate()` | A click |
| 3 | For a process that isn't an app: `SIGTERM` | A click |
| 4 | Force quit: `forceTerminate()` or `SIGKILL` | Steps 2–3 tried, 10 seconds passed, and a second confirmation |

- `terminate()` returning `true` means the request was sent, not that the app quit. Watch for the real exit.
- An app that hasn't quit may be showing "Save changes?". Say: "Word may be asking you to save. Check its window." Offer **Show Word** before Force quit.
- Never force automatically, and never put Force quit on the default button or the Return key.
- Force quit text: "Force quit Word? Unsaved changes will be lost."

## Check identity before every signal

macOS reuses PIDs. Between the scan and the click, a PID can belong to a different process.

Save this at scan time: PID, start time (seconds and microseconds), executable path, user ID.

Read all of it again immediately before a signal. If anything differs, don't send. Rescan and say "That changed while we were looking."

## Protected processes

Never quit or signal:

- PID 0 and 1, and Wholdit itself
- Any process belonging to another user or root
- Any executable under `/System`, `/usr/libexec`, `/usr/sbin` or `/sbin`, **except** user apps in `/System/Applications` (Preview, TextEdit, Music) and `/System/Volumes/Preboot/Cryptexes/App/System/Applications` (Safari)
- By name, whatever the path: `Finder`, `Dock`, `WindowServer`, `loginwindow`, `SystemUIServer`, `ControlCenter`, `mds`, `mds_stores`, `backupd`, `coreaudiod`, `launchd`, `diskarbitrationd`
- Docker, OrbStack and Colima engine processes

User-started tools in `/bin` and `/usr/bin` (`zsh`, `python3`) are not protected by path, but shells follow the "Show Terminal" rule.

`ProcessGuard` in `WholditKit` enforces this. `ProcessActions` must call it itself, so a UI bug can't get around it. Resolve symlinks in the path before comparing.

## Drives

- Never force an eject in v1. Don't offer it as a fallback.
- Never say "Safe to unplug" on a timeout, a guess, or because the volume disappeared from a list.
- If another program ejected it, say "Safe to unplug" only when macOS reported the release while the hardware was still there, and nothing else on that disk is mounted.
- If the drive vanished because someone pulled it out, say so plainly.
- Name every volume on the disk that will eject.

## Files

- Wholdit never deletes, moves or renames a user's file.
- Unlock changes only the user lock flag. No `chmod`, `chown` or ACL edits.
- Never follow symlinks when changing a flag.
- Unlocking more than one item needs a confirmation with the count. `FileActions` refuses without it.
- Check that the same item (device and inode) is still at that path before unlocking.

## Honest wording

| Situation | Say | Don't say |
|---|---|---|
| Nothing found, still blocked | "Something is using this, but macOS won't show me what." | "No problems found" |
| Scan timed out | "This is taking too long. I checked part of it." | "Nothing is using it" |
| Quit request sent | "Asked VLC to quit…" | "VLC closed" |
| Likely, not certain | "May be…" | A flat statement |

## Privacy

- No network code. The app needs no internet access.
- Don't log file names or paths in release builds. Mark them `.private` in `Logger`.
- "Copy report" (for bug reports) replaces the home folder with `~` and shows the text before copying.

## Required tests

- [x] Every protected name and path is refused by `ProcessActions` directly
- [x] Safari and Preview are allowed
- [x] Another user's process is refused
- [x] A changed start time, path or user blocks the signal
- [x] Force without an earlier polite attempt is refused
- [x] Force before 10 seconds is refused
- [x] Unlocking a symlink never changes its target
- [x] A failed eject can never lead to the "safe" state
