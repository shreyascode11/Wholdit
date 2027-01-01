# Findings

What was seen on a real Mac. **This file wins over the other docs.**

## The first experiments (26 December 2026)

Tested on macOS 27.2.1 (26B131), Mac16,12, Apple M4, lsof 4.91. Nothing in this part was tested on macOS 14 to 26 or on Intel. See "Older Macs" for those. All drive tests used disk images made for the test, not physical drives.

### Answers

| Question | Answer |
|---|---|
| Does the eject error include the blocking PID? | **Yes.** See "Drives" |
| Does lsof list the same process? How fast? | **Yes**, same PID. 0.14 to 0.26 s |
| Does the status item take a drop while clicks still work? | **Half answered.** Clicks work, tested with in-process events. The drop needs the hand test |
| What does dragging a drive put on the pasteboard? | **Open.** Needs the hand test; the spike logs it |
| Can a file dropped from the Trash be read without Full Disk Access? | **Yes.** The drop grants access to that file. Without a drop it can't be read |
| For `python3 -m http.server`, do we get folder and start time? | **Yes**, both |
| lsof fixtures saved? | **Yes**, in `WholditKit/Tests/WholditKitTests/Fixtures/` |

### What the docs had wrong

`DETECTION.md` has been corrected for each of these.

1. **lsof can't see other users' processes at all.** It listed none of the 120 root processes, and none owned by `postgres`. Port 5432 was in use by `postgres`, but lsof returned exit 1, empty stdout and empty stderr: the same as "nothing found". Trusting lsof alone would call a busy port free. `/usr/sbin/netstat -anv -p tcp` named it (`postgres:629`) when run from a terminal. **It does not work for our own builds: see Milestone 1.**
2. **NUL-separated output (`-F0`) does not give raw file names.** lsof still escapes them: a newline is printed as `\n` and a backslash as `\\`. With no locale set, Hindi, accents and emoji become `\xe0\xa4…`. Set `LC_ALL=en_US.UTF-8` for lsof, and still decode the escapes.
3. **Exit code 1 can come with good results.** `lsof +D` on a folder with open files returned exit 1, correct output and empty stderr. So did two mount points when only one was busy. The old rule would have reported "couldn't check".
4. **The naming order could quit the wrong app.** Walking up the parents of a Python server started from an editor's terminal reaches the regular app `Code` (VS Code). The old rule 2 would show "Quit Code" for a Python server. The Python binary also sits inside a `Python.app`, so rule 3 matches it too. Shells and developer tools must be recognised first.
5. **`volumeIsInternal` is `nil` for a disk image**, not `false`. Refuse only when it is `true`.

### Drives

- A failed eject returns `NSCocoaErrorDomain` 769. `userInfo` holds the PID under `NSFileManagerUnmountDissentingProcessIdentifierErrorKey`, as an `NSNumber`. The underlying error is `NSMachErrorDomain` 49168 (device busy).
- The PID was present for an open file, a memory-mapped file and a working folder (`cwd`), on APFS, HFS+, exFAT and FAT32. exFAT and FAT32 volumes are mounted through `fskit` here; lsof works on them.
- **It names one process only.** With two holders on a volume, the error gave one PID. lsof is needed for the rest.
- **The error can be about a sibling volume.** Ejecting volume 1 while only volume 2 was busy failed, and `NSURL` in `userInfo` pointed to volume 2. Read that key to say which volume is stuck.
- After a failed eject, all volumes were still mounted (two APFS volumes, and two HFS+ partitions).
- **An eject can fail after the volumes are off** (30 December 2026). macOS unmounts first and lets go of the disk last. When a program says no to that last step, the error is the same 769 with a PID, but without `NSURL`, and `NSDebugDescription` says "DADiskEject(disk6) had dissenter". The volume is gone from the list while the disk is still attached. Seen on GitHub's Intel Mac with macOS 15 (it was over at the next look), and repeated here with a program that objects through Disk Arbitration (its PID is given) and with one that has `/dev/disk6` open (the PID is 0). Until 0.10.0, Wholdit called this "blocked", and "Safe to unplug" on the next try.
- **An APFS drive has two disks that can be refused**, the container and the real one. Ejecting the real one doesn't ask programs that object to the container, so a retry has to ask about the container first.
- Failures took about 0.1 to 0.3 s; successes 0.1 to 0.4 s. The completion handler runs **off the main thread**.
- lsof can check several mount points in one call.
- A mapped file shows up under the descriptor `txt`. "Is running from this drive" is wrong for a plain data file, so check that the name is the process's own executable.
- Not tested: a holder owned by root, such as Spotlight. lsof won't show it (item 1). The error's PID may be the only clue.

### Processes

- `sysctl` with `KERN_PROC_PID` gives start time (with microseconds), user ID and parent for every process tried, including root's. `proc_pidinfo` failed for other users' processes. Use `sysctl` for `ProcessIdentity`.
- `proc_pidpath` worked for every process tried, including root's.
- For a PID that doesn't exist, `sysctl` returns **0 with size 0**. Check the size, not only the return code.
- `NSRunningApplication` is `nil` for editor helper processes, so rule 2 (parents) is needed for them. VS Code's `localizedName` is "Code".

### Ports

- lsof shows IPv4 and IPv6 listeners as two rows under one PID. Merge on PID and port.
- Port 5000 and 7000 were held by `ControlCenter`, as `DETECTION.md` says.
- netstat cuts names at 16 characters and they can contain spaces (`Code Helper (Plu:82884`). Don't split its lines on spaces. Take the PID and look up the name separately.

### Speed

| Action | Measured |
|---|---|
| All listening ports, lsof | 0.02 s |
| Volume scan, lsof | 0.14 to 0.26 s |
| `+D` on 50,000 files on the internal SSD | 0.7 s |

A slow pendrive was not measured, so keep the timeouts and Cancel.

### Menu bar and Trash

- Two designs were built: A (`hitTest` returns `nil`) and B (takes the click and forwards it). Both pass clicks to the button.
- **macOS reported both test icons as not visible**, right at the edge of the notch. Probably the menu bar was full, but that is not confirmed. The fallback in `ARCHITECTURE.md` (open the app again to show a window) matters.
- **Dropping normal files on a window works.** Three files dragged by hand (two from a folder in Documents, one from the Desktop) arrived as `public.file-url` plus `com.apple.finder.node`, and all could be opened. This was an ordinary window, not yet the non-activating `NSPanel` from `ARCHITECTURE.md`.
- Without a drop, an app without Full Disk Access can `lstat` a file in the Trash but can't open it (errno 1), and can't list the Trash. An app **can** read a file it moved to the Trash itself, so don't use that as a test.
- **With a drop, the same app could open a Trash file.** One file was tested, dropped on the window. Folders from the Trash were not tested.

### Setup problems

- **Xcode and XcodeGen are not installed**, only the Command Line Tools. The first experiments didn't need them. The app target does. `swift test` can't find its testing plugin without Xcode, so `scripts/test.sh` points it there.
- About 7.5 GB of disk was free. Xcode needs more than that.
- `hdiutil create` and `attach` still work but print a deprecation warning in favour of `diskutil image`.
- A 20 MB APFS image can't hold a second volume. Use a sparse image (1500 MB worked) for sibling tests.

## The engine (26 December 2026)

Same Mac and macOS version.

### netstat returns nothing for some apps

`netstat -anv -p tcp` printed **0 bytes with exit code 0** when an ad hoc signed program started it. That covers every development build of Wholdit. The first version of the port check then said "Port 5432 is free" while `postgres` held it.

| Started by | Signature | netstat output |
|---|---|---|
| Our command-line tool, also through `/bin/sh` | Ad hoc | Empty |
| The same with Hardened Runtime | Ad hoc | Empty |
| A small app opened with `open` | Ad hoc | Empty |
| Apple's Python, and a script run with `swift` | Apple tools | Full |
| Python from python.org, Node | Developer signed | Full |

It looks as if the signature of the calling program decides, but Apple's reason was not found. A Developer ID build of Wholdit **may** get full output. Not checked yet.

What the code does now:

- Only a trial `bind` (`PortProbe`) may call a port free. It was right for all eight ports checked by hand.
- netstat may add a name. An empty answer proves nothing.
- In a stress test of about 14,600 rounds, `PortProbe` never missed a listener. Right after a port closes it can still say "taken" for up to 30 ms, if another process was being started at that moment. So check more than once after freeing a port.
- About 1 in 1,000 times it says "unsure", probably because another program has a live connection on that port number. Unsure is never shown as free.
- If the port is taken and nobody can be named: "Something is using port 5432, but macOS won't show me what."

### Other notes

- A binary's name can't identify a system process on its own, because anyone can name a file `mds`. The known-names table applies only to paths in macOS's own folders.
- Safari really runs from `/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app`, as `SAFETY.md` says.
- lsof prints a control byte (0x01) and the plain text `^A` the same way. Such a name can't be recovered exactly.
- Building with only the Command Line Tools prints linker warnings about a missing search path. They come from the tools, not from our code.

## Drives (26 December 2026)

- Volumes that eject together are found by walking up the I/O Registry to the last whole disk. This works for APFS too, where a volume sits on a virtual disk on top of the real one.
- In the macOS 27 SDK, `@State` is a macro that only full Xcode can expand. The app uses an alias, `ViewState`, so it also builds with the Command Line Tools.
- `Process.waitUntilExit()` hung for minutes when called from an async test. Don't use it in async code.
- While the screen is locked, macOS reports windows at about 90% of their size. Don't measure layout then.
- The app also builds with Xcode 27.3, with no warnings.
- Not tested: a real pendrive, network drives and SD card slots.

## Ports (26 December 2026)

- **Homebrew has two names for its service files**: `homebrew.mxcl.<name>.plist` and the newer `sh.brew.<name>.plist`. Both were in `~/Library/LaunchAgents` on this Mac. Checking only the first would miss MySQL, and then Wholdit would close it and Homebrew would start it again.
- `ControlCenter` holds ports 5000 and 7000 while AirPlay Receiver is on. The settings page exists, but the button that opens it waits for the hand test.
- Listing all ports with their project folders took 0.46 s, with 24 ports in use.
- An app can have a second, invisible copy. A headless Chrome held port 9483 beside the normal Chrome. macOS didn't treat it as a normal app then. That can change, see "Running without a window".
- Colima's ports are held by a plain `ssh`. It is recognised by its arguments, and never closed.
- Not tested with the real thing: Docker, OrbStack and Colima. No container was running, so those tests use made-up processes.
- Debug builds have no Hardened Runtime flag, because they are ad hoc signed. `scripts/release.sh` checks the flag on the release build.

## Files (26 December 2026)

### What the docs had wrong or missed

- **A locked folder protects the files directly in it.** The file itself looks normal. This was missing from `DETECTION.md`.
- **`access(parent, W_OK)` isn't enough.** With a "deny delete_child" rule on the folder it said yes, but deleting failed. `_RMFILE_OK` said no, correctly.
- **macOS can be asked directly.** `faccessat` with `_DELETE_OK` agreed with a real `rm` for all nine test items. For `Safari.app` it says yes although the system protects it, so the flags are checked too.
- **Append-only files** (`chflags uappnd`) can't be deleted either. Wholdit says it can't tell why, because this is rare.

### Other notes

- The check works on a file in the Trash from an ordinary app, without Full Disk Access and without a drop. Opening that file still fails.
- `~/Documents` and `~/Library` have an "everyone deny delete" rule from macOS.
- `lchflags` on a symlink leaves the target alone. A locked item inside a locked folder can be unlocked directly.
- Checking 64,000 items for locks and permissions took 0.3 s. `lsof +D` on the same folder took 1.6 s. All of `~/Documents` hit the 15 second limit and said so.
- **Chrome runs from a hidden copy of itself**, so by path it looked like a second, unknown program.
- Locks are real in daily life: one project's `.git` folder on this Mac has 4,003 locked files.
- Not tested: a big folder dropped from Desktop, Documents or Downloads. macOS may ask for permission there.

## Plunk and the first screens (26 December 2026)

- SwiftUI only builds its accessibility tree when an assistive app asks for it. Setting `AXEnhancedUserInterface` on our own app from inside makes it do so, which let us read what VoiceOver would say. That showed that the switches and the port field had no name.
- `ImageRenderer` at a small scale drops thin shapes. The icon is drawn large and then made smaller.
- The menu bar image, the panel and the app icon all come from `PlunkShapes.swift`.
- The first launch demo uses a locked file that Wholdit makes itself in the temporary folder. Wholdit doesn't delete it; macOS clears that folder.
- Checked inside the real window: the demo from welcome to pop with only the Return key, Escape (also from the port field), and that the top edge stays put when the content changes.
- Not tested: VoiceOver itself, Reduce Motion switched on in System Settings, and open at login. Turning that on would have changed this Mac's settings.

## Ejects started somewhere else (26 December 2026, macOS 27.2.1)

The first hand test ended in Finder's own message: "one or more programs may be using it", without a name. So Wholdit now listens for ejects from anywhere.

- Disk Arbitration's unmount approval callback fired for `diskutil eject`, `diskutil unmount`, `hdiutil detach` and `umount`, both when they failed and when they worked. Finder's requests are in the system log in the same form.
- Finder retried every 2.2 s for about 30 s while its message was open.
- After a clean release the volume path became empty 0.12 s before the hardware disappeared, so the two can be told apart.
- Checked in the running app with a disk image: the window opened from closed with the right name, stayed as it was during retries, showed "Safe to unplug" after the release, and the front app kept its focus.
- Fixed on the way: if Finder's retry was faster than Wholdit's, Wholdit said that the drive "was disconnected before macOS finished with it".
- Not tested: a drive that is really pulled out.

### macOS's own message after we eject (macOS 27.2)

The message belongs to `UnmountAssistantAgent`, not to Finder. Its texts were read through Accessibility, with throwaway disk images.

| What holds the disk | Does the message keep trying? | Blocker quits, macOS ejects | Blocker quits, Wholdit ejects first |
|---|---|---|---|
| A mapped file, as Preview does with a PDF | Yes, every 2.2 seconds | Changes to "was ejected" with an OK button | Stuck on "Trying to eject", each try fails with error 768 |
| A video open in QuickTime Player, or `tail` on a file | No | Can't happen | Stays until the user closes it |

- So Wholdit waits for macOS's next try. Checked with the real app: the message changed about 2 seconds after the click on Quit.
- "Was ejected" was still showing after 44 seconds, so the user has to click OK.
- Wholdit doesn't close the message itself. The agent is a protected system process, and clicking in its window would need the Accessibility permission.

## The release build (26 December 2026)

- A normal Release build only ran on Apple Silicon, and it carried `get-task-allow`, which notarization rejects. Both are fixed in `project.yml`, and `scripts/release.sh` checks them.
- The README's GIF is the real app: a disk image called USB STICK, a video held open by QuickTime Player, and an eject from another program. The frames come from Wholdit's own window at true speed. The dot that shows the click was added afterwards. The still pictures show sample data.
- With one app running twice, Wholdit asks only the copy that has the item open, because it follows the parents of that process.
- Not tested: running on a real Intel Mac, signing and notarizing.

## Everyday situations, and sleep (26 December 2026)

Tried with disk images and programs made for the test:

| Situation | Result |
|---|---|
| An app opened from a disk image | Named, and the disk was free as soon as it quit |
| Server, archive tool or copy with a file or folder on the drive | Named |
| Terminal inside a folder on the drive | Named with the app that hosts it, no quit button |
| A `.dmg` that is still open as a disk | Held by `diskimages-helper`, and our advice to wait was wrong. Fixed |
| A Terminal command writing to a file | Named, but the advice `cd ~` was wrong. Fixed |
| Dev server in a project folder, a video in QuickTime Player, a locked file, a locked folder, another user's file, Safari, AirPlay on port 5000 | All explained correctly |
| Quick Look of a text file | Didn't hold the drive |
| A damaged app opened from a disk image | macOS refused to open it, and `syspolicyd` (root) kept the disk for at least a minute. lsof can't see that. The refusal's PID is the only clue |

- When the eject was started in Finder we don't get that PID. Then the card says "won't eject", and **Try again** finds the name, because Wholdit asks for itself.
- macOS lists the requests to stay awake of all users without admin rights. On this Mac, one editor had kept it awake for 5 days without a break.
- Sound shows up under `coreaudiod`, with the PID of the app it works for.

## Who made that sound? (26 December 2026, macOS 27.2.1)

The feasibility test for 1.2. Answer: **yes**, without any permission, from an app that was opened normally by an admin user.

| Sound | What Core Audio says | What the log says | Result |
|---|---|---|---|
| `afplay`, `say`, 0.08 s to 4 s | The tool itself | Nothing | Named, with the app it was started from |
| System beep | `systemsoundserverd` | `inClientPID 33135(osascript)` | Named after about 1.4 s |
| Notification with a sound | `systemsoundserverd` | The PID of Notification Center, and 0.02 to 0.04 s before it `app:"com.apple.ScriptEditor2"` | Named. **Settings…** opens the right page |
| A web page in an app | `com.apple.WebKit.GPU` | Nothing | Named after its app, once its helper name was used |
| A file with only silence | The tool, as playing | Nothing | So we say "using the speakers" |

- Listening to `IsRunningOutput` of one program works only with the wildcard scope, and never for a program that opened after we did. The device's own news comes on every start.
- In 6 hours, WhatsApp logged 189 notifications with a sound "as none", which means that nothing appeared. It plays its sound itself. Counting those lines would have named the wrong app.
- macOS keeps the Mac awake for 2 seconds while any app opens (`runningboardd`, `…:FBApplicationProcess`). Such an app was wrongly listed under "Keeping your Mac awake". Fixed.
- Not tested: a user who isn't an admin (the log should then be closed to us), headphones, AirPlay, calls, and macOS 14 to 26.

## Which browser tab? (26 December 2026, macOS 27.2.1, Brave 159.1 and Chrome 159.0)

Tried with separate copies of both browsers and our own test pages. Answer: **yes**, with the Accessibility permission.

| Step | Result |
|---|---|
| Name the playing tabs | 0.05 s, also with 34 tabs on screen, in front or behind, pinned or not |
| Mute (Brave) | Worked with 2 and 7 tabs, in about 0.1 s, without changing tabs |
| Mute with 20 tabs or more | Brave keeps the button on the tab but switches it off (`AXEnabled` 0). It was still on with 14 |
| Mute in Chrome | Switched off, even with 3 tabs. So Wholdit offers **Show** there |
| Close | 0.3 s, from the front and from behind. Afterwards the tab that was in front is in front again |
| Pause with the play/pause key | The browser said that the tab was quiet after 2.4 s |
| Pause a page that makes its sound itself (Web Audio) | **Doesn't work, and the key can go to another player.** Most likely it started one in another browser during this test. That is why Wholdit undoes such a press |
| Quit the browser | Asked the normal way, gone within a few seconds |

- With many tabs, the tab in front has only a close button, and the ones behind only the mute button. The first version relied on seeing both and failed.
- Pinned tabs never have a close button.
- **In full screen, macOS lists every tab four times**, by two ways that are each there twice. They are the same element (`CFEqual`). One video was shown as "4 tabs are playing", and couldn't be paused. In a window each tab is listed once.
- **From another desktop, `AXWindows` and `AXChildren` are empty**, but `AXMainWindow` and `AXFocusedWindow` still give the main window with all its tabs. A reference to a window that was seen earlier keeps working from anywhere. **Mute** worked on two windows on two other desktops, without moving to them. **Show Tab** goes to the right desktop.
- With 1200 points of width, only 34 of about 75 tabs were listed. The rest don't fit in the strip.
- **The permission belongs to a signature, not to a name.** An ad hoc signed app is known to macOS only by the hash of that one build (`designated => cdhash H"…"`). After the next build, the switch in System Settings was still on, and `AXIsProcessTrusted()` said no. With a certificate made on this Mac, the requirement is `identifier "dev.wholdit.Wholdit" and certificate leaf = H"…"`, the same for every build. The certificate doesn't have to be trusted for that. `scripts/sign-local.sh` does it.
- Changing another browser's tabs with AppleScript was dropped. It needs a second permission, and it reached the wrong copy of the browser.
- Not tested: Edge, Safari, Firefox, a page that asks "Leave site?", and tabs in the Brave sidebar.

## An outside review, checked (26 December 2026)

Each claim was compared with the code, and measured where possible.

| Claim | Result |
|---|---|
| A tool stuck inside macOS makes `CommandRunner` wait forever | **True.** Now it gives up 1 second after the timeout |
| No way out of a slow eject | **True.** "Stop waiting" appears after 3 seconds |
| Finder's ejects are ignored for an hour after a cancelled eject | False. The mark always ends with the eject, after 30 seconds at most |
| An old file card comes back after a disk image was ejected | **True.** Fixed, for all finished results |
| Listening for sounds costs too much | False. 0.04 s of processor time in 30 s with sound playing and the window closed. Checking once a second is needed, because macOS doesn't tell when one program stops while another goes on |
| Without the log, beeps are missed and Wholdit doesn't say so | False. They are heard through `systemsoundserverd` and listed as "A short sound". But a log that failed once did erase older names. Fixed |
| Podman and Rancher Desktop could be quit | **True.** Now explained like Docker. Not tried with the real apps |
| Helpers that macOS starts have nothing to quit | **True.** Now it's their app, when exactly one copy is running |
| Unlocking thousands of files blocks the app | False. 4,003 files take 0.07 s |
| The window opens at every login when the icon is hidden | **True.** Fixed, but not tried with a real login |

## The Trash and Finder's right-click menu (26 December 2026, macOS 27.2.1)

Tried with our own files and a small test app in the real Trash.

| Question | Answer |
|---|---|
| Can an app list the Trash? | No, "Operation not permitted". Also not after the user chose a folder in the file picker, which can't even be opened at the Trash |
| Does lsof name open files in the Trash? | **Yes**, without any permission, whether they were opened before or after they were trashed |
| Is it always called "Trash"? | No. Finder says **"Bin"** in British, Indian and Australian English, and "Trash" in its other English versions. Wholdit picks the word the way Finder picks its language. `FileManager.displayName` says "Trash" even where Finder says "Bin", so don't use it |
| An app that is trashed while it runs | `proc_pidpath` and lsof give the new place, `NSRunningApplication.bundleURL` the old one. So it had no "Quit" button at first. Fixed |
| Can locked items be found from outside? | No. That needs a drop of the item |
| Finder's right-click menu | "Check with Wholdit" appears directly in the menu for a file, from a build that was opened once |
| Opening Wholdit through that menu | Works also when it isn't running, 10 of 10 times. The first failures came from our test tool, which cleared its clipboard too early |

## What jumped to the front? (26 December 2026, macOS 27.2.1)

Tried with small test apps of our own.

| Question | Answer |
|---|---|
| Does macOS tell when an app comes forward? | **Yes**, also for apps without a Dock icon, and without a permission. It doesn't tell why, or who asked for it |
| Can we tell when the last click or key press was without a permission? | **Yes**, and how many there were. Never which key |
| How exact is that? | Counted 0.05 to 0.49 s late, and dated up to half a second early. So Wholdit looks back after 0.6 s |
| Does it happen for real? | Yes. Brave came forward during the first test with no click or key press for 36 s |
| Can any app push itself forward? | Not always. macOS sometimes refused an app that activated itself. Opening a running app (`open`, `NSWorkspace.open`) always worked |
| Can an app take the keyboard without coming forward? | **Yes**, with a floating panel. macOS then says nothing, so Wholdit can't see it |
| Is typing noticed? | Yes. A test app that came forward in the middle of typing was named, and quit from the card |
| "Any input" is always the latest input | False on GitHub's machines, which have no keyboard or mouse. Nothing depends on it |
| CPU with the window open | About 1%. Nothing runs until an app comes forward |

## The new window (26 December 2026, macOS 27.2.1)

| Question | Answer |
|---|---|
| Does an `NSColor` with a stronger version for Increase Contrast work in SwiftUI? | **No.** SwiftUI hands it the plain light or dark appearance, whatever the setting is. A `ShapeStyle` that reads `colorSchemeContrast` works |
| Is `inLiveResize` only true while someone drags an edge? | **No.** An animated `setFrame` counts as a live resize, with all its messages. Without a check, the window would remember a height that nobody chose |
| Is text on Liquid Glass readable over everything? | **Not by itself.** With plain glass, bright colours behind the window shine through the text. With a 70% frost, supporting text has at least 5.0:1 over black, white and red |
| Does glass make the window slow? | No. 97 photos a second during a whole eject |
| Does glass show up in a drawing of the view (`cacheDisplay`)? | **No**, macOS draws it on screen. An app can photograph its own windows without a permission, and `--film` and `--photos` do that in debug builds |
| Does `icon(for: .volume)` give a drive? | **No**, a folder. The real icon of a connected drive is right. For a drive that is gone, `External.icns` from `IOStorageFamily.kext` is used |
| Is the close button always at the same height? | **No.** Its middle is 16 pt from the top here, because the title bar is 32 pt high. With 28 pt it would be 14. `NSWindow.frameRect(forContentRect:styleMask:)` tells |
| Does `onGeometryChange` report again when a card comes back before it has faded out? | **No.** SwiftUI brings the old view back, and its size hasn't changed. After a quick **Check Again** the window kept the height of the short "Checking…" card: 220 instead of 268 pt, with the buttons cut off. Now the height of every card is remembered by its id. Measured after the fix: no change of height over several checks of a port and of a locked file |

## Where a drive works, and changing it (26 December 2026, macOS 27.2.1)

- `statfs` on images made with `hdiutil`: `exfat` 0, `msdos` 2 for FAT32, `hfs` 0, `apfs` 1. Not seen on a real drive: `ntfs`, and `msdos` with another subtype.
- New exFAT drives get `.fseventsd` and more within a second, so "empty" can't mean "no files at all".
- On exFAT, almost every file has a `._` twin, because macOS notes which app made it (`com.apple.provenance`). `getxattr` on the file reads the twin.
- exFAT can hold symlinks that a Mac understands, and names with `?`. Windows can't open those names.
- `IOMedia` lists parts that aren't mounted. An image with two parts was seen as such after one was unmounted.
- `diskutil eraseDisk ExFAT` on an image gives a new volume number, and the size of the whole disk stays the same to the byte.
- The whole way was done in the real app with a 73 MB image: copy, Disk Utility opened with the window still in front, erase, noticed by itself, copied back, ejected. The checksum of the file was the same on all three.
- Not tested: a real pendrive, NTFS, a drive over 2 TB, a full Mac, a cable pulled half-way, and the files in Windows itself.

## Running without a window (27 December 2026, macOS 27.2, Chrome 159)

Found on this Mac: two copies of Chrome, neither with a window. One had run for 19 hours with `--headless=new` and a port for remote control. The other was the normal one, started with `--no-startup-window`.

| Question | Answer |
|---|---|
| Does `terminate()` close a headless Chrome? | **No.** It returns `true`, and the copy was still there almost a minute later. The Dock's Quit is probably the same request |
| Does `SIGTERM`? | **Yes**, within 0.5 s, also after an ignored `terminate()`. The other copies went on running |
| Does macOS list it as an app? | **Not always.** Two new ones had the policy `prohibited`, the 19 hours old one `regular` |
| What did Wholdit do with it before? | When it wasn't listed, Wholdit fell back to "the only running Chrome", so **the button would have quit the normal one**. Shown by a test, fixed |
| Can windows be listed without a permission? | Yes: owner, place and size. The list has minimised windows and those on other desktops |
| Does an app without windows own nothing? | **No.** It has several strips of 1470 x 33 pt for its menus, on a display of 1470 x 956 |
| Can a closed window be told from a minimised one? | **No**, when the app keeps it in memory. Both are in the list and not on screen |
| How long does the look take? | Well under half a second for the whole tool, start included |

- **macOS closes apps without a window by itself, and goes on listing them.** Preview and QuickTime Player were found without a window, and ten minutes later their programs had ended. `NSWorkspace` still had them as normal apps, with `isFinishedLaunching` false, and `lsappinfo` said `(terminated)`. Safari had been like that for days.
- **Asking such an entry to quit does nothing.** On macOS 27.2, `terminate()` and `forceTerminate()` both return `true` for it, and it is still listed seconds later. Opening the app in the background and hidden, and asking that new copy to quit, does clear it. Tried on two real leftovers: Preview by hand and QuickTime Player with `ProcessActions.removeDot`, each gone after 0.5 s, with no window on screen and the same app in front all the time.
- macOS decides by itself when to close an app like that. Clock and Activity Monitor, left without a window, and two small test apps weren't closed in 7 to 10 minutes.
- Notes, Mail and others own a square of 500 pt that is never on screen. A test app got one from a single text field, so it says nothing about a window.
- Checked with the real code: a headless Chrome made for the test was found, closed and gone after 1.2 s, and both other copies were still there.
- Not tested: Firefox and other apps with `--headless`, Edge, a second display, and Stage Manager.

## Older Macs (27 December 2026, GitHub's computers)

These are virtual Macs without a person in front of them: macOS 15.8 (Apple chip and Intel) and macOS 26 (Apple chip and 26.7.3 Intel). They show whether the app builds, opens, draws its screens and passes the tests. They say nothing about real drives, dragging, sounds or permissions. **Nobody has tried macOS 12, 13 or 14.**

| What | Result |
|---|---|
| Wholdit opens and stays open | Yes, on macOS 15 with both chips |
| Checking a file on macOS 15 | **The whole app could end.** Swift's `async let` crashed in the system's own code (`asyncLet_finish_after_task_completion`, `swift_task_dealloc`, SIGABRT) in `FileInspector`. The code now uses two ordinary tasks, see `both`. Don't use `async let` |
| `netstat -anv -p tcp` on macOS 15 | It has separate `pid` and `epid` columns instead of `process:pid`. Wholdit couldn't read who holds a port of another user. Fixed, with the real lines as a fixture |
| Ejecting on a slow Intel Mac | Took longer than the 30 s we wait. We say that macOS gave no answer, and at the next look the disk was gone |
| Icons on macOS 26 for Intel | Asking macOS for the icon of an app never returned. A tiny program that asks only for TextEdit's icon got no answer in 40 s either, so it's that computer and not Wholdit. The screens aren't drawn there in the tests |

## Who uses the camera? (27 December 2026, macOS 27.2)

| What | Result |
|---|---|
| Lines of Control Center, category `sensor-indicators` | After each change, the full list of who uses what: `mic:`, `cam:`, `scr:` or `loc:`, and the identifier of the app. A real call is the fixture, with names and times changed |
| At the end of that call | Off and on again within a few hundredths of a second |
| Reading them | About 2 s for 24 hours, 0.75 s for 2 minutes |
| A screenshot | `scr:com.apple.systemuiserver` for a few thousandths of a second |
| Asking four cameras whether they are in use | An answer from each, with no permission, no question from macOS, and no light |

- **Not seen yet:** the same lines on macOS 12 to 26, where Wholdit may only be able to say "Your camera is on". Also not tried: a user who isn't an admin, two apps on one camera at the same time, and quitting an app during a real call.

## An app that needs long to close (29 December 2026, macOS 27.2)

WhatsApp 26.46.74 kept the Mac awake, and after Quit Wholdit said "I couldn't ask it to quit". The system log and a small test app show why.

| What | Result |
|---|---|
| Did WhatsApp get the request? | **Yes**, within 0.01 s. It answered "later" and closed by itself 35 s afterwards, once its background work was done |
| What does macOS say about it until then? | It is a background app now: the policy `prohibited`, as for a helper. Apps made from an iPad version do this as soon as they are asked |
| What did Wholdit make of that? | It took it for a part of an app. **Asking again was refused, and force would have been too.** Shown with the test app, fixed |
| Asking again while an app closes | `terminate()` returns `true`, and nothing else happens |
| How to tell such an app from a helper | It has a `launchDate`, has finished launching, runs the main program of an app that isn't inside another one, and doesn't declare `LSBackgroundOnly`. Of the 29 programs with that policy on this Mac, none passes all of it, and none had a `launchDate` |

- The test app goes to the background when asked and closes 16 s later. It can be asked again, also from another screen, and forced after ten seconds. By hand: `WHOLDIT_SLOW_APP=<app> scripts/test.sh --filter LiveClosingAppTests`.
- Not tested again with WhatsApp itself.

## Who blocks the shortcuts? (29 and 30 December 2026, macOS 27.2)

Tried with small test programs that switch Secure Input on, and that end by themselves.

| What | Result |
|---|---|
| `kCGSSessionSecureInputPID` | In the session dictionary only while Secure Input is on. `ioreg` gives the same number, in 0.04 s when asked for just that part, and 5.7 MB of text when asked for everything |
| **Whom does it name?** | **Always the app in front, never the one that holds it.** Tried with a tool, an app in the background, a helper inside an app, Apple's `osascript`, and Python. When another app came to the front, the number changed to that app |
| Is the real holder written anywhere else? | Not in `ioreg`. No other place was found |
| The holder ends, or is killed | Secure Input goes off at once |
| A real password field, in a Mac window and on a web page in Chrome | It lets go within 0.1 s when another app comes to the front, and takes it again afterwards |
| A window like Wholdit's takes the keyboard without coming to the front | The password field does **not** let go. So Wholdit has to come to the front for the test |
| The app itself, with a test program that holds it all the time | Wholdit came to the front in 0.3 s, said "Something is blocking your shortcuts" 10 s later, and gave the front back to the browser |
| The app itself, with a test program that lets go after six seconds | **It blamed the browser, which had only been in front.** Now an app is named only when it goes off within a second. Fixed, with a test |

| The app itself, with a real password field in front | "Pass was hiding your typing", Pass being the test app. That is right |
| Coming to the front while Wholdit isn't active, and nobody has just clicked | macOS refuses, with the old call and with the new one. The card then says "Your typing is hidden right now" and names nobody |

- So on macOS 27, "1Password is blocking your shortcuts" can't be said. Any tool that shows that number names an innocent app there.
- **Not seen yet:** the same check after a real click on Wholdit's menu, Secure Keyboard Entry in Terminal, the lock screen as the holder and whether locking and unlocking helps, a real password manager that got stuck, and what the number means on macOS 12 to 26.

## Who uses the internet? (30 December 2026, macOS 27.2)

| What | Result |
|---|---|
| `nettop` for 5 seconds | 5.0 s, and 7.2 s of processor time: about 1.4 cores. `-c` ("less intensive") saves nothing here |
| The first sample | Everything since each program started, up to days ago |
| Is it right? | A test program that read 300 KB (307,200 bytes) each second was measured with 314,000. A download limited to 2 MB each second was "2.6 MB" in the app, because `curl` loads in bursts |
| Names | Cut to 15 characters, without quotes. Tried: dots, commas, spaces, Hindi, and a line break, which splits the line in two. The PID was right for all of them |
| A program that ended during the 5 seconds | Still in the second sample, but it can't be named any more |
| Many short connections | Counted |
| Traffic inside this Mac | Counted, but gone with `-t external` |
| The home network | **Counted**, also with `-t external`: pages from the router. `nettop` can't leave it out |
| **The Mac sleeps in between** | The "5 seconds" took 15 minutes and had everything from that time |
| Web views | macOS calls the helper "Raycast Networking", so it can be given to its app |
| Tunnels without a VPN | Six, `utun0` to `utun5`, none with an IPv4 address |
| The app itself | Named the test download, ran one `nettop` when asked twice, and none was left right after the window closed |

Looked at later the same day, on purpose:

| What | Result |
|---|---|
| **A VPN that is on** (Cloudflare WARP), with a `curl` download | `utun6` had an IPv4 address, so it was recognised. With `-t external` only `CloudflareWARP` was there (11.6 MB in 5 seconds), and **`curl` was missing**. With `-t undefined` as well, both were (11.0 and 10.0 MB), and nothing from inside this Mac |
| **iCloud Drive**, a 700-byte file | `cloudd` and `nsurlsessiond` moved about the same. So `nsurlsessiond` can be iCloud too, not only an app |
| **A shared drive (SMB)**, only connecting to it | The bytes belonged to `kernel_task`, PID 0. Before, Wholdit would have said "Something has just closed" |
| **A macOS update**, `softwareupdate --download` | `softwareupdated` moved 1.7 MB. That was only the list: the package was already on this Mac |

- **Not seen yet:** a big file in iCloud Drive, the download of a whole macOS update, a Time Machine backup (no backup disk is set up here), reading a big file from a network drive (macOS didn't let the test program), other VPNs, a big download in Chrome, and `nettop` on macOS 12 to 26.

## What works the Mac the hardest? (1 January 2027, macOS 27.2.1, Apple M4 with 10 cores)

Measured before any app code was written, with small test programs that end by themselves. The start was `/usr/bin/top -l 2 -s 5 -stats pid,cpu,command`.

| Question | Answer |
|---|---|
| Does it run without admin rights? | **Yes.** `top` is a setuid tool of macOS. It also answered a small app, ad hoc signed with Hardened Runtime and opened with `open`, unlike `netstat` |
| Are `WindowServer` and `kernel_task` in it? | **Yes**, and all other programs of macOS. `kernel_task` is PID 0 |
| The first sample | 0.0 for everything |
| What does `top` itself cost? | 0.47 s of processor time in 5.5 s: about a tenth of one core, or 1% of this Mac. `nettop` needs 1.4 cores. `-F` (no frameworks) saves nothing here |
| Is it right? | The order is, the number is a bit low. One busy core: Activity Monitor 99.5, `top` 92.4, the program itself 99.8. Three: 299.2, 277.1 and 299.5. The second sample includes the time `top` needs to start. A third one was exact (99.9) |
| An Intel program | Listed like any other, with the same number |
| Decimal sign | Always a point, in German, French, Hindi, Arabic and without a locale |
| A sign after the PID | The manual says `+`, `-` or `*` can follow. Never seen here |
| **The summary line** | **Drops a zero.** "5.7% sys" means 5.07: only then do the three numbers add up to 100. `host_statistics` gives the same total without that (35.2 against 34.7) |

**Names can't be trusted.** They are cut to 16 bytes, also in the middle of a Hindi letter. Spaces, commas, tabs and numbers stay as they are. A line break splits the line in two, so a program called `new⏎77 55.5 kernel_task` **made up a line for PID 77**. Without `command` there is nothing to fake: `-stats pid,cpu` gives two numbers in each line, and the name comes from the PID anyway.

**`top` doesn't see short programs.** A program that started during the 5 seconds has 0.0, and one that ended isn't listed, although both kept a whole core busy.

| What ran | The whole Mac | All lines of `top` together | First in the list |
|---|---|---|---|
| Nothing special | 2 to 6% | The same | Less than 10% of one core |
| Three busy cores | 35% | The same | The right program |
| 210 short programs, one after another | **61%** | **1%** | `kernel_task` with 2% of a core |
| A real build (`swift build`) | **61%** | **6%** | `swift-package` with 24% of a core, and then `kernel_task` |
| The graphics chip, 99% busy for 12 s | 6% | 5% | Spotlight. The program that did it wasn't among the first six |

- So the first in the list may only be named when the list explains most of the work. The total has to be measured next to it. Otherwise: a lot of short programs are running, and macOS doesn't show which.
- `ProcessInfo.thermalState` stayed "nominal" all the time, also after 12 seconds with the graphics chip busy.
- **The finished check** was right about a program of 351% of a core ("about a third"), and about a small test app with three busy cores: named, asked to quit, gone, and a second look confirmed it. By hand: `WHOLDIT_BUSY_APP=<app> scripts/test.sh --filter LiveHeatTests`
- **Not seen yet:** a Mac that is really hot, `kernel_task` while it slows the Mac down, a Mac that sleeps in between, a Mac with a fan, Spotlight or Photos at full work, and all of this on Intel and on macOS 12 to 26.

## Is the memory full? (1 January 2027, macOS 27.2.1, Apple M4 with 16 GB)

Measured before any app code was written. Everything here works without admin rights, also from a small app, ad hoc signed with Hardened Runtime and opened with `open`.

**Memory pressure:** `kern.memorystatus_vm_pressure_level`, read with `sysctlbyname`. One number of 4 bytes, and no waiting.

| Value | Meaning in Apple's source | Activity Monitor draws |
|---|---|---|
| 1 | `NOTE_MEMORYSTATUS_PRESSURE_NORMAL` | Green (`systemGreenColor`) |
| 2 | `..._WARN`. Two inner levels, "warning" and "urgent", are both 2 | Yellow (`systemOrangeColor`) |
| 4 | `..._CRITICAL` | Red (`systemRedColor`) |
| Anything else | Not in the source | **Green**, too. Wholdit must say that it got no answer |

- **It's the same number.** Activity Monitor's program reads this very name, and picks the third colour for 4, the second for 2 and the first for everything else. Read in its code, because the value was 1 all the time here. The height of its graph is another number (`memorystatus_get_level`).
- There is no 3. The same three numbers are public as `DISPATCH_MEMORYPRESSURE_NORMAL`, `WARN` and `CRITICAL`.
- A name that macOS doesn't know gives error 2 and no number. That's how "no answer" looks.
- When it changes, by [Apple's source](https://github.com/apple-oss-distributions/xnu/blob/main/osfmk/vm/vm_pageout.c): yellow when less than about half of the memory can still be used without compressing more, red under about a third or when the compressed memory itself is nearly full. Back to green only above 60%, so it stays yellow for a while after an app has closed. This Mac was at 61 to 63% and green.

**Swap:** `vm.swapusage` works, too. **1.3 GB of swap were in use while the pressure was normal**, and it didn't move in 10 seconds. So swap says nothing about now.

**Memory per app:** `/usr/bin/top -l 1 -stats pid,mem`

| Question | Answer |
|---|---|
| Is one sample enough? | **Yes.** Memory is an amount and not a speed. 0.5 s instead of 5.5 s, and 0.4 s of processor time. Between runs 2 s apart, about 25 of 820 lines changed |
| Is it what Activity Monitor shows? | **Yes, by Apple's own manual:** `man footprint` says that the `MEM` column in `top` and the "Memory" column in Activity Monitor are the same count. Its window wasn't read here, because it only opened on another desktop |
| Is it right? | The same as `proc_pid_rusage` (`ri_phys_footprint`) for 519 of 520 programs of this user, within 3% or 1 MB. The other one was growing. That call refuses the 306 programs of other users, and `top` doesn't |
| Not the same as | Resident memory (`ps`): a database had 453 MB, and 7 MB of it resident. The rest was compressed or swapped |
| How it's written | `15M`, `640K`, `1440M`. Whole numbers, also in German, Arabic and Hindi. From 10 GB on only whole GB (`12G`), by the source of `top`. With two samples a `+` or `-` follows, with one it doesn't |
| All lines together | 15.5 GB on a Mac with 16 GB. Compressed memory counts in full, so the sum can be more than the Mac has. Never say it as a share of the memory |

**Helpers matter more than for the processor.** Brave was 4.6 GB in 29 programs, and its largest single one had 1.1 GB. Visual Studio Code was 1.9 GB in 16.

- **The finished check** took 0.9 s. With a pretended "yellow" it named Brave (4.7 GB), Visual Studio Code (2.0 GB) and `WindowServer` (540 MB), the same as adding up by hand.
- **Not seen yet:** yellow and red on a real Mac, whether quitting an app turns it green and how fast, a program over 10 GB, virtual machines, Intel, and macOS 12 to 26. macOS can simulate yellow without filling the memory (`memory_pressure -S -l warn`), but only with an admin password.
