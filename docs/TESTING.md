# Testing

## Three layers

| Layer | Runs | Covers |
|---|---|---|
| Unit | Every change, in seconds | Parsing, naming, safety rules, wording, state changes |
| Integration | Before a change is finished | Real lsof, a real disk image, real ports |
| Hand | By the user | Pendrives, dragging, feel, other people's apps |

## Unit tests that matter most

**lsof parser**
- One process with many files, many processes, no output
- Names with spaces, quotes, emoji, Hindi, newlines and a leading `-`
- Output cut off in the middle
- Fields we don't know: skip them, don't crash

**Command runner**
- Output larger than the pipe buffer (over 64 KB) doesn't hang
- Timeout ends the child process
- Cancelling ends the child process
- Exit 1 with empty stderr is "nothing found". Exit 1 with an error is "couldn't check"

**Naming**
- Chrome helper → Google Chrome
- `node` in `~/code/shop` → Node, from `shop`
- Shell in Terminal → shell, hosted by Terminal
- Unknown parent → no guess

**Safety**
- The whole list at the end of `SAFETY.md`

**Shortcuts**
- Stuck needs ten seconds with the same process behind another app
- The app in front is never called stuck
- Typing that is free again only after a while names nobody

**Internet**
- Only the second sample counts
- Names with commas, dots and line breaks don't hide the PID
- A Mac that slept in between, a timeout and an empty answer are never "quiet"
- One measurement at a time, and none after the card is closed

**Hot or loud**
- Two samples or no answer, and no names from `top`
- Helpers are added up, and two apps that are close are both named
- Work that isn't in the list is never blamed on the first one in it
- macOS and tools never get a Quit button, and an app that came back is no success
- By hand, with a test app that keeps three cores busy: `WHOLDIT_BUSY_APP=<app> scripts/test.sh --filter LiveHeatTests`

**Memory**
- Only 1, 2 and 4 are an answer, and swap never changes it
- Sizes from `top` with every unit, and no list when one line can't be read
- "Fine again" only when macOS says it after the app has closed
- No words about cleaning, scores or harm in any screen

**States**
- A late result from an old inspection is ignored
- A failed eject can't reach "Safe to unplug"
- A partial scan never shows "nothing is using it"

## Integration tests

Each test creates what it uses and cleans up, even on failure.

- **Drive:** make a 20 MB disk image with a unique name, attach it, hold a file open from a child process, check that it is blocked and named, end the child, eject.
- **Port:** listen on port 0 so macOS picks a free one, find it, free it, check.
- **File:** make a temporary file, set the lock flag, detect, unlock, check.
- **Format:** `WHOLDIT_DISK_TESTS=1 scripts/test.sh --filter FormatDiskTests` makes disk images, copies them, erases them with `diskutil` and copies back. It takes 20 seconds, so it runs only when asked. Run it after every change to `DriveCopier` or `FormatModel`.
- **Symlink:** link to a locked file, try to unlock the link, check that the target is still locked.

Never use a fixed port such as 3000, a real drive, or a process that the test didn't start.

Tag the drive tests so they can be skipped where disk images can't be attached, such as some CI machines.

## On GitHub

GitHub's computers have few processors, so `scripts/test.sh` runs the tests one by one there. A test that needs something to happen at an exact moment must hold it there (see `stoppingLeavesAnUnfinishedFolder`), not hope to be fast enough.

## Speed targets

Measure on the user's Mac and write the results in `FINDINGS.md`.

| Action | Target |
|---|---|
| Panel opens | Under 0.2 s |
| Ports list | Under 1 s |
| Single file | Under 1 s |
| Drive scan | Under 3 s for most drives |
| Idle | About 0% CPU. No background scanning |

## Reporting a hand test

```text
Case:      pendrive blocked by VLC
macOS:     __   Mac: __
Expected:  VLC named, quits, drive ejects
Got:
Pass?
```
