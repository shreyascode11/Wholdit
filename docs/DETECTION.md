# Detection

How Wholdit finds the blocker. What was seen on a real Mac is in [FINDINGS.md](FINDINGS.md), and it wins over this file. A claim marked **[verify]** hasn't been tested yet.

## The main tool: lsof

Use `/usr/sbin/lsof`, which ships with macOS. The faster `libproc` calls (`proc_listpidspath`) exist, but Apple's header calls them private interfaces that may change, so they are not used in v1. Keep lsof behind the `OpenFileScanning` protocol so it can be swapped later.

Rules for every call:

- Use `Process` with an argument array. Never `/bin/sh -c`.
- Always pass `-n -P`, so there are no slow DNS or port-name lookups, and `-w` to silence warnings.
- Ask for machine-readable output with `-F`, using NUL-terminated fields (`0`). File names are still escaped (`\n`, `\t`, `\\`, `\xe0`), so decode them.
- Run lsof with `LC_ALL=en_US.UTF-8`. Without it, Hindi, accents and emoji come back as `\x` escapes.
- Read stdout and stderr **while the process runs**. Waiting for exit first can deadlock when the pipe fills.
- Set a timeout: 5 seconds for ports and single files, 15 for volumes and folders. Kill the lsof we started when it expires.
- **Exit code 1 is ambiguous.** lsof returns 1 for "nothing found", for errors, and sometimes with good results. Use stdout if there is any. Treat empty stdout with clean stderr as "nothing visible to us". Treat empty stdout with an error as "couldn't check".

### The commands

```text
Single file      lsof -n -P -w -F0pcLfan -- <path>
Folder (deep)    lsof -n -P -w -F0pcLfan +D <path>
Whole volume     lsof -n -P -w -F0pcLfan -- <mount point>
One port         lsof -n -P -w -F0pcLfn -iTCP:<port> -sTCP:LISTEN
All listeners    lsof -n -P -w -F0pcLfn -iTCP -sTCP:LISTEN
Working folder   lsof -n -P -w -a -p <pid> -d cwd -F0n
```

Field letters: `p` PID, `c` command, `L` user, `f` descriptor, `a` access mode, `n` name. Output is grouped: a `p` line starts a process, and `f` lines under it are its files.

Descriptor meaning, for wording:

| Descriptor | Meaning | Wording |
|---|---|---|
| number | An open file | "has `file` open" |
| `cwd` | Current folder | "is working inside this folder" |
| `txt` | Program code or a mapped file | "is running from this drive" only if the name is the process's own executable on the drive. Otherwise "has `file` open" |

Notes:
- `+D` walks the entire tree and can be very slow on big folders. Run it in the background with Cancel.
- Without admin rights, lsof shows only the user's own processes. Processes of root and other users are missing without any error. If we find nothing and macOS still refuses, say: "Something is using this, but macOS won't show me what."

## Case 1: drives

### Step 1: identify the volume

From the dropped URL, read `volumeURLKey`, `volumeNameKey`, `volumeIsEjectableKey`, `volumeIsRemovableKey`, `volumeIsInternalKey`, `volumeIsLocalKey`.

- Refuse the startup disk and internal volumes.
- An external SSD can report "not ejectable" and "not removable". Accept it if it is not internal **[verify]**.
- `volumeIsInternal` is `nil` for disk images. Refuse only when it is `true`.
- Disk images (`.dmg`) and network drives are accepted. Test both.

### Step 2: try the eject

```swift
FileManager.default.unmountVolume(
    at: url,
    options: [.allPartitionsAndEjectDisk, .withoutUI]
) { error in ... }
```

If it fails, the error's `userInfo` can contain `NSFileManagerUnmountDissentingProcessIdentifierErrorKey`: the PID of a process that refused. This is our best evidence. **Merge** it with the lsof results, because it names one process and there may be more. The `NSURL` key says which volume is stuck, and it can be a sibling of the one we asked for.

`.allPartitionsAndEjectDisk` unmounts every volume on the disk. Find the sibling volumes first and tell the user. Scan each of them for blockers.

### Step 3: explain and retry

After the user's fix, wait up to 3 seconds for the process to exit, then eject again. Show "Safe to unplug" only when the completion handler reports no error.

### Ejects started somewhere else

`EjectWatcher` asks Disk Arbitration to be told about every unmount (`DARegisterDiskUnmountApprovalCallback`) and always answers "no objection". This covers Finder, `diskutil`, `hdiutil` and `umount`.

```mermaid
sequenceDiagram
    actor You
    participant Finder
    participant macOS
    participant Wholdit
    participant VLC
    You->>Finder: Eject SANDISK 64
    Finder->>macOS: Eject this disk
    macOS-->>Finder: Refused, it's in use
    macOS-->>Wholdit: An eject failed
    Wholdit->>macOS: Who has files open on it?
    macOS-->>Wholdit: VLC, lecture.mp4
    Wholdit->>You: VLC is holding SANDISK 64
    You->>Wholdit: Quit VLC and Eject
    Wholdit->>VLC: Please quit
    VLC-->>Wholdit: Closed
    Wholdit->>macOS: Eject this disk
    macOS-->>Wholdit: Done
    Wholdit->>You: Safe to unplug
```

- The callback comes **before** the eject and never says how it went. Wait one second. If the volume is still mounted, scan it.
- Finder asks again every 2.2 seconds while its message is open. Requests less than 4 seconds apart are one attempt, and the user hears about it once.
- **macOS's message gets the first turn.** After the blocker is gone, and only while that message is still trying (its last request is under 3 seconds old), wait for its next tries: up to two after quitting, one after a click on Eject. Eject ourselves only if those fail or stop. If we eject first, the message stays on "Trying to eject" forever. When there was just one request, eject at once.
- If nobody can be named, stay silent until the same volume is asked for a second time. That proves that the first request failed and isn't just slow.
- Ignore requests that Wholdit made itself, and don't interrupt a quit that is in progress.
- Only look. Never eject, because the user asked another program to do that.
- When the volume path becomes empty while the hardware is still there, macOS let go of it properly. When no other volume on that disk is mounted, "Safe to unplug" is true. If the hardware is gone too, it may have been pulled out, so don't say it.

### Known holders

| Holder | What to say | Fix |
|---|---|---|
| Normal app | "VLC has `lecture.mp4` open." | Quit the app |
| Shell in Terminal or iTerm | "A Terminal window is inside `Projects`." | **Show Terminal**. The user types `cd ~` |
| Quick Look | "A preview is still open." | Ask the user to close it, then retry |
| Finder | "Finder is still busy with this drive." | Wait and retry. Never quit Finder |
| macOS's security check (`syspolicyd`) | "macOS is still checking an app from this drive for safety." | Wait and retry. If it stays, only a restart helps |
| Spotlight (`mds`, `mds_stores`, `mdworker`) | "Spotlight is indexing this drive." | Wait and retry |
| Time Machine (`backupd`) | "Time Machine is backing up." | Wait. Never stop it |

Only claim what we know. An open file does not prove that a video is *playing*, so say "has it open".

## Case 2: files

A file can have several problems. Run every check and list all the results.

**A disk image that is open as a disk** can't be deleted until the disk is ejected. `hdiutil info -plist` says which disk belongs to the file. Name it and offer to eject it. Don't blame `diskimages-helper` and don't say "wait", because waiting never helps.

**macOS decides, our checks explain.** `faccessat(path, _DELETE_OK, AT_SYMLINK_NOFOLLOW)` answers "may I delete this?" without changing anything. Give a permission or access rule as the reason only when that says no. When it says no and no check explains it, say "I can't tell why". The one exception is macOS's own protection: for `Safari.app` the answer is wrongly yes, so the protection flags count by themselves.

| Check | How | Fix |
|---|---|---|
| Doesn't exist | `lstat` | Explain |
| Read-only drive | `volumeIsReadOnlyKey` | Explain |
| Locked | `UF_IMMUTABLE` in `st_flags` | **Unlock** |
| The folder around it is locked | `UF_IMMUTABLE` on the parent | **Unlock** that folder, by name |
| System-locked or protected | `SF_IMMUTABLE`, `SF_APPEND`, `SF_NOUNLINK`, `SF_RESTRICTED`, `UF_DATAVAULT` | Explain; no button |
| Parent folder doesn't allow it | `access(parent, _RMFILE_OK)`, which also sees access rules | Explain |
| Sticky folder, different owner | `S_ISVTX` on parent, plus owner check | Explain |
| Access rule blocks deletion | The first ACL entry about deleting that applies to this user is a deny | Explain |
| Open in an app | lsof | Quit the app |

Notes:
- Deleting depends mainly on the **parent folder's** permissions, not the file's own.
- Unix allows an open file to be deleted, so "open" is not always the real reason. List locks and permissions **before** open apps.
- Use `lstat`, and never follow a symlink when unlocking. Otherwise we could unlock a different file.
- For a locked folder, check the folder itself. Search inside for locked items with a limit and a Cancel button, and show the count before unlocking more than one.
- Unlock with `lchflags`, which never follows a symlink, and keep all other flags. Read it back to confirm.
- For an app bundle, also look for a running app with that bundle URL. Then say only "Chrome is running", not which of its own files it has open.
- For an app bundle, leave out parts of macOS that have its files open. Notification Center reads texts from Chrome, and that never stops Chrome from being deleted.
- For a shortcut (symlink), don't run lsof. It would report who has the original open.
- The Trash is privacy-protected. Dropping a file from the Trash gives access to that file (seen on macOS 27.2.1). Never require Full Disk Access in v1.
- **"Check the Trash"** can't point lsof at the folder. `LsofScanner.trash()` lists all open files of the user (about 18,000 in 0.25 seconds) and keeps those for which `Trash.contains` is true: `~/.Trash`, iCloud Drive's, and `.Trashes/<user>` on other drives. The other files are dropped at once and never shown.

## Case 3: ports

For each listener, collect: port, address, process name, PID, user, working folder, start time.

- Merge IPv4 and IPv6 rows for the same process and port.
- lsof misses ports held by root or another user (seen with `postgres` on 5432). `/usr/sbin/netstat -anv -p tcp` can give the PID, but for ad hoc signed builds it prints nothing and reports success. Use it to add a name, never as proof. Its names are cut short, so look the name up from the PID.
- **Only a trial `bind` may call a port free.** If the port is taken and nobody can be named, say so.
- Project name = last part of the working folder. If the folder is `/` or the home folder, leave the name out.
- Validate typed ports: 1 to 65535.
- Default list: ports held by the user's own processes, developer tools first. Put system ones under "Show system ports".

Special holders:

| Holder | Behaviour |
|---|---|
| Docker (`com.docker.backend`, OrbStack, Podman's `gvproxy`, Rancher Desktop, or Colima's `ssh` tunnel) | "A container is using this port. Stop it in Docker." No kill button |
| `ControlCenter` on 5000 or 7000 | "AirPlay Receiver uses this port." Offer to open System Settings |
| Anything run by Homebrew services (`homebrew.mxcl.<name>.plist` or `sh.brew.<name>.plist` in a LaunchAgents folder) | It restarts if killed. Suggest `brew services stop <name>` and offer to copy the command |
| Another user or root | Explain; no button |

After freeing a port, check at 0.5 seconds and again at 2 seconds. If it is taken by a new PID, say "Something restarted it" and name the parent process if known.

## From process to a name people know

Raw names such as `Google Chrome Helper (Renderer)` mean nothing to most people. Resolve in this order:

0. If the executable is a shell or a developer tool (`zsh`, `node`, `python`, `java`…), name it as that and **stop**. Its parent app is only its host. Otherwise a server started in an editor's terminal would offer to quit the editor.
1. `NSRunningApplication(processIdentifier:)` has a normal bundle → use its name and icon.
2. Walk up the parents to find the app's main process. Accept a parent only if this process lives inside that app's bundle. Any other parent is just where it was started. Stop at PID 1.
3. The executable path contains `.app` → use the **outermost** `.app`. If it contains none, use the bundle that macOS gives for that PID. Chrome runs from a hidden copy in `/private/var/folders`.
4. The process is in the known-names table (`mds` → Spotlight, `backupd` → Time Machine).
5. Fall back to the command name.

Cases to handle:
- For a shell, the shell is the blocker and Terminal is only its host. Offer **Show Terminal**, never "Quit Terminal", because that would close every window.
- Some helpers are started by the system, so their parent is PID 1. If steps 1–3 fail, don't guess the owner.
- Group several helpers of one app into one row.
- `node`, `python` and `java` are tools, not apps. Name them with their project folder.

## Case 4: sleep

`IOPMCopyAssertionsByProcess` lists every request to stay awake, for all users, without admin rights.

- Count `PreventUserIdleSystemSleep` and `PreventSystemSleep` (the Mac), and `PreventUserIdleDisplaySleep` (the screen). Read `AssertionTrueType`, because `AssertType` can hold an older name for the same thing.
- Ignore `powerd`, which keeps the Mac on whenever the screen is on, and `UserIsActive`, which only means that someone is using it.
- `AssertionOnBehalfOfPID` names the real app. Without it, every app that plays sound would be called `coreaudiod`.
- `AssertStartWhen` gives the age. Show the oldest request of each app.
- `pmset -g` with `sleep 0` means that the Mac is set to never sleep by itself. Say that instead of "nothing".
- No answer from macOS is "I couldn't check", never "nothing".
- After quitting, wait a second and look again. Say "can sleep again" only when the list is empty and the setting allows it.

## Case 5: sound

Two sources, because neither knows everything:

| Source | Knows | Doesn't know |
|---|---|---|
| Core Audio's list of programs (`kAudioHardwarePropertyProcessObjectList`, `kAudioProcessPropertyIsRunningOutput`) | Who uses the speakers now, by PID | Who asked for a beep or notification sound. Those all come from `systemsoundserverd` |
| The system log, read with `/usr/bin/log show --last 2m` | Who asked `systemsoundserverd`, and which app a notification belongs to | Anything that plays its own sound |

- **Listening:** each output device tells when anyone starts to use it. Then look at the list at once and again after 0.05, 0.15 and 0.4 seconds, and once a second while something plays. A program's own "is playing" news never comes for one that has just opened.
- **The log is only read while the window is open.** It takes about 0.7 seconds.
- **Notifications:** the app is in the `usernoted` line "Presenting <NotificationRecord app:…", a few hundredths of a second before the sound. It counts only when it says `"sound"`, isn't shown "as none", came at most 0.5 seconds earlier, and no second app fits.
- **What has closed isn't listed.** If the PID is gone or belongs to a newer program, the sound is left out. For an app, its main process counts, because the helper that played often ends by itself. The price: a small tool that beeps and ends at once is never named.
- **`corespeechd` is left out.** It listens for "Siri" while anything plays and counts as playing itself.
- "Using the speakers", never "playing": a program can keep them on in silence.
- The wording of log lines is private to macOS and may change. Then the sound is still listed, with "macOS doesn't say whose".

### Which browser tab

For Brave, Chrome, Edge and Chromium. All tabs of a browser play through one helper, so Core Audio can't tell them apart. The browser tells VoiceOver, though, and we read the same thing:

- A tab is an `AXRadioButton` with the subrole `AXTabButton`. Its title is `Page title – Audio playing - Memory usage - 17 MB`, or `Audio muted`.
- The words differ by language. `TabPhrases.swift` has them for every language of Brave and Chrome 159, taken from their own `locale.pak`. **In a new browser version, look the English text up again. The numbers of the texts change with every version.**
- A page can have the same words in its title. The last ones count. Without a mute button on the tab, only the memory in use may follow them.
- Never go below an `AXWebArea`: that is the page itself.
- `AXWindows` only has the windows of the desktop in front. So the main window (`AXMainWindow`, `AXFocusedWindow`) is asked for too, and every window that was seen before is remembered and asked again. Windows are noticed when another desktop or another app comes to the front, when Wholdit starts, and when it looks at the tabs.
- What can't be seen: tabs in a window on another desktop that isn't the main one and wasn't seen since Wholdit started, tabs that don't fit in the tab strip, and calls and floating videos, where the browser shows another word instead. Then say so.
- Safari and Firefox are named as apps, without tabs.

## Case 6: coming to the front

`NSWorkspace.didActivateApplicationNotification` tells which app came forward, but not why. The why is worked out from how long ago the last input was (`CGEventSource.secondsSinceLastEventType`, no permission needed), in `FocusRules`:

| What happened before | Verdict |
|---|---|
| A click or a special key in the last 3 seconds, or Command or Shift in the last 1.5 | The user did it |
| Another desktop came up, and the trackpad or pointer moved in the last 3 seconds | The user swiped |
| The app is younger than 30 seconds, and there was input since just before it started | The user opened it |
| No key press in the last 3 seconds either | **By itself** |
| A key press in the last 1.5 seconds, and at least 3 more after it came | **While typing.** Return can open an app too, but then people wait for it |
| Anything else | Not sure, so nothing is listed |

- **macOS counts input in batches**, up to half a second late and dated up to half a second early. So look 0.6 seconds later, and again after 1 more second for the typing.
- Not listed: the lock screen and what follows it, the next app after one closed, an app that returns within a minute because the other one stepped back, and Wholdit.
- **What can't be seen:** a small floating panel can take the keyboard without coming forward, and macOS says nothing about that. Nor does it say who asked an app to come forward. So never say "nothing did it", and never "it did this on purpose".

## Case 7: where a drive works

`statfs` names the format. It costs nothing, because the list of drives reads it anyway.

| `f_fstypename` | Subtype | Shown as | Mac | Windows |
|---|---|---|---|---|
| `exfat` | 0 | exFAT | Yes | Yes |
| `msdos` | 2 | FAT32, files up to 4 GB | Yes | Yes |
| `msdos` | other | FAT, files up to 2 GB | Yes | Yes |
| `apfs`, `hfs` | any | APFS, Mac OS Extended | Yes | No |
| `ntfs` | any | NTFS | Only reads, without an extra driver | Yes |
| Anything else | | Nothing. We don't guess | | |

- `MNT_RDONLY` says whether this Mac can write to it right now.
- **Other parts of the disk:** every `IOMedia` with `Leaf` set whose top disk is this one, mounted or not. The small EFI and Microsoft Reserved parts don't count, because every erase makes them again.
- **Time Machine:** the APFS role `Backup`, or a folder `Backups.backupdb`.
- **The drive after the erase** can have a new name and a new number. It's the only empty one with exactly the same number of bytes, once the original is gone.
- On exFAT and FAT, macOS keeps the tags of `x` in a second file, `._x`. The copier brings them along with `x`, and copies a `._x` on its own only when it doesn't belong to anything.

## Case 8: running without a window

Two different things, and both need no permission:

| What | How it is recognised |
|---|---|
| **An invisible copy** | The main program of an app (`X.app/Contents/MacOS/…`) with `--headless`, `--headless=…` or `-headless` in its arguments. Helpers, tools inside an app and plain programs don't count |
| **An app with no window** | It has a Dock icon, has finished opening, and owns nothing in `CGWindowListCopyWindowInfo` except strips for its menus (as wide as a display, at its top, at most 50 pt high) and the helpers below |

- Also no window: two squares of 500 and 64 pt that are never on screen, with their top 500 pt above the bottom left corner of a display. macOS makes them in every app where text is typed.
- **An app can be listed as open after its program has ended.** macOS closes apps without a window by itself when they allow it (`NSSupportsAutomaticTermination`), and goes on listing them, with `isFinishedLaunching` false. When the PID is gone and no other copy of the app runs, say that it only looks open. There is nothing to quit, but its dot can be removed, see `docs/SAFETY.md`.
- Look at all windows, not only those on screen, or apps on other desktops and minimised ones would be listed.
- **A closed window that the app keeps in memory looks like a minimised one.** Such an app isn't listed. So never say "every app has a window".
- Nothing younger than a minute is listed. It may still be opening, or be in the middle of a short job.
- Each copy is an entry of its own, with its own button. Only apps that may be quit are listed.
- No windows at all is a failed check, never "nothing".
- After closing an invisible copy, look again after a second. If a new one runs, say so, and don't close that one by itself.
- The arguments can contain passwords, so they are never shown or logged. Who started a copy isn't known, so only say who often does.

## Case 9: camera, microphone and screen

Two sources, and neither ever opens a camera or a microphone:

1. **What macOS writes about its own dots.** Control Center logs every change as a full list of who uses what:

   ```text
   log show --last 1440m --style ndjson --predicate 'process == "ControlCenter" AND category == "sensor-indicators" AND eventMessage BEGINSWITH "Active activity attributions changed to"'
   Active activity attributions changed to ["mic:com.example.chat", "cam:com.example.chat"]
   ```

   `cam`, `mic` and `scr` count. `loc` is the location, and it's left out. The first look reads 24 hours, later ones only what is new.
2. **The camera itself.** `kCMIODevicePropertyDeviceIsRunningSomewhere` says whether anyone uses it, not who. Virtual cameras are left out, because they have no lens and no light.

Rules:
- Only lines of the Control Center that runs now count. An older one can't have written that something ended.
- When both disagree about the camera, the camera is right. If it's on and nobody is named, look again after 0.8 s, then say "macOS doesn't say for which app".
- Under one second is a screenshot, or an app that checks whether there is a camera. It isn't listed. Off and on again within a second is one use.
- The start screen only lists what is on. What ended in the last 2 minutes is on the page "Camera, Microphone, Screen…", without a button.
- macOS writes the identifier of the app, not its PID. **With several running copies it can't be told which one it is**, so the app is named and there is no button to quit it.
- No lines is "couldn't check", not "nobody". The one exception: a macOS that was seen to write them (27), and a Control Center that started within the time that was read.
- After quitting, "Your camera is off" is only said after a new look that worked.
- Users who aren't admins can't read the log. Then only "Your camera is on" is left, without a name.

## Case 10: shortcuts that stopped working

While you type a password, macOS hides the keys from all other apps. That is **Secure Input**. An app that forgets to switch it off blocks text expanders, shortcut apps and window managers.

| Question | Source |
|---|---|
| Is it on? | `IsSecureEventInputEnabled()` |
| Who does macOS name? | `kCGSSessionSecureInputPID` in `CGSessionCopyCurrentDictionary()`. Only if it isn't there: `/usr/sbin/ioreg -a -w 0 -d 1 -k IOConsoleUsers`, and only our own user's session |
| Who is in front? | `NSWorkspace.frontmostApplication` |

**On macOS 27 the name is worthless.** It is always the app in front, not the one that holds it (see `FINDINGS.md`). So the rule must never lead to a name there, and it doesn't.

A real password field lets go within 0.1 s when another app comes to the front. That gives the test: when someone asks, Wholdit comes to the front itself, and then gives the front back.

| What happens then | Answer |
|---|---|
| It was off from the start | "Nothing is blocking your shortcuts" |
| It goes off within a second | The app that was in front had it. That is normal, and it can be named |
| It goes off later | "Nothing is blocking your shortcuts any more". **No name**, because it could have been anyone |
| It stays on for 10 seconds | Stuck. Named only if the process that macOS names was behind another app all that time |
| The user switches apps in between, or macOS doesn't let Wholdit come forward | "Your typing is hidden right now". Names nobody, and asks to check again |

Rules:
- Stuck needs the same process for 10 seconds, behind another app. More than 3 seconds between two looks starts the count again.
- What was proven stays until it goes off, or until somebody else has it.
- `loginwindow`, and a process that no longer exists: blame no app. Suggest locking and unlocking, then restarting.
- Terminal has a switch for this in its menu, **Secure Keyboard Entry**. Explain it, and offer no Quit, because that would close every window.
- After quitting, look again. Still on is no success, and whoever is stuck now gets named.
- Looked at once a second, and only while the window is open. The row on the start screen needs proof, so it's rare on macOS 27.
- Two apps that use the same shortcut can't be seen. Say so when nothing is blocked.

## Case 11: who uses the internet

```text
/usr/bin/nettop -P -x -n -d -s 5 -L 2 -t external -J bytes_in,bytes_out
,bytes_in,bytes_out,
Brave Browser H.808,88747,299120,
,bytes_in,bytes_out,
Brave Browser H.808,5012,18577,
```

- **Only the second sample counts.** The first is everything since each program started. Not exactly two samples is no answer.
- **Read each line from the right.** Names are cut to 15 characters, aren't quoted, and can contain commas, dots, spaces and line breaks. The number after the last dot is the PID, and `ProcessResolver` gives the real name.
- Helpers count for their app, and web views for the app they belong to.
- `-t external` leaves out what stays inside this Mac. **The home network can't be left out** without reading addresses, so the card says that it can be included.
- It uses more than one processor core. So it runs only when someone opens the card or presses **Check Again**, one at a time, with a limit of 9 seconds. Closing the card or the window ends it.
- If it took more than 8 seconds by a clock that goes on during sleep, the Mac slept in between. Then the numbers are thrown away.
- Under 25 KB each second isn't listed. Below that, "Your internet is quiet".
- The first is only called the one that uses the most when it's at least 1.5 times ahead. Otherwise both are named, and neither has a button on that card.
- PID 0 (`kernel_task`) is the core of macOS and has no program to look up. It's "macOS itself", never "closed". Shared drives (SMB) are read and written by it, so the card says that a network drive can be the reason.
- What closed before it could be named is "Something has just closed". The short name from `nettop` is never shown.
- After 20 seconds the card says "was" and "a moment ago" instead of "is" and "right now".
- After quitting, measure again. If the app is back, it's no success.

| Program, only in macOS's own folders | Said as |
|---|---|
| `cloudd`, `bird`, `cloudphotod` | iCloud is syncing |
| `softwareupdated`, mostly down | macOS is downloading an update |
| `backupd`, mostly up | Time Machine is backing up |
| `nsurlsessiond` | macOS is downloading something. It's for an app or iCloud, and macOS doesn't say which |
| `kernel_task` | macOS itself is using the most internet |
| Anything else of macOS | Its own name, and "It's part of macOS" |

**VPN:** a tunnel (`utun`, `ipsec`, `ppp`) that is up and has an IPv4 address. macOS has tunnels of its own, but without one. With `-t external` alone, everything then belongs to the VPN's own app. So with a VPN on, `-t undefined` is added: that's where the apps behind the VPN are. The same bytes are then listed twice, once for the app and once for the VPN's app, and the card says so. It doesn't guess which app the VPN's is.

## Case 12: what works the Mac the hardest

```text
/usr/bin/top -l 2 -s 5 -stats pid,cpu
PID    %CPU
32650  276.8
32649  92.2
```

- **Only the second sample counts.** The first is 0.0 for everything. Not exactly two samples, or one line that can't be read, is no answer.
- **Never ask `top` for names.** They are cut off, and a line break in one makes up a line for another program. `ProcessResolver` gives the real name.
- Helpers count for their app. At most three are listed, and nothing under a tenth of a core.
- 100 is one core. Wholdit never shows that number, only the share of the whole Mac in words: "about a third of the processor".
- **`top` misses programs that start or end while it watches.** So `host_statistics` measures the whole Mac next to it. From 15% busy on, when the list explains less than half of it, or when more is missing than the first in the list (and than a tenth of the Mac), nobody is blamed: "I can't see what is working your Mac".
- **Quiet** means that no app uses half a core, and the whole Mac is less than 15% busy. Busier than that without one that stands out is "Several things are working at once".
- The first is only called the hardest when it's at least 1.5 times ahead. Otherwise both are named, and neither has a button on that card.
- `ProcessInfo.thermalState` "serious" or "critical" is "macOS says that your Mac is hot". A hot and quiet Mac may still be cooling down, or the graphics chip is busy, which this check can't see. Never say that fans are loud or that an app heats the Mac: nothing measures that.
- It runs only when someone opens the card or presses **Check Again**, one at a time, with a limit of 9 seconds. Closing the card or the window ends it. If it took more than 8 seconds by a clock that goes on during sleep, the numbers are thrown away.
- After 20 seconds the card says "was" instead of "is".
- **Quit** is only for apps. Tools are named and left to the person who started them.
- After quitting, measure again. If the same program runs again, it's no success, also when it rests for now.

| Program, only in macOS's own folders | Said as |
|---|---|
| `WindowServer` | macOS is drawing your screen. An app that draws a lot can be the reason, and macOS doesn't say which |
| `mds`, `mds_stores`, `mdworker`, `mdworker_shared`, `mdbulkimport` | Spotlight is indexing your files |
| `photoanalysisd`, `mediaanalysisd` | Photos is looking through your pictures |
| `backupd` | Time Machine is backing up |
| `kernel_task` (PID 0) | macOS itself. It slows other apps down when the Mac is hot, so it can be a sign of the heat and not the cause. [Apple says so](https://support.apple.com/HT207359): it "responds to conditions that cause your CPU to become too hot", and "does not itself cause those conditions" |
| Anything else of macOS | Its own name, and "It's part of macOS" |

## Case 13: is the memory full

```text
kern.memorystatus_vm_pressure_level: 1
/usr/bin/top -l 1 -stats pid,mem
PID    MEM
806    1440M
```

- **Only memory pressure decides**, never swap or "memory used". It's the number that Activity Monitor draws in green, yellow and red.

| Value | Said as |
|---|---|
| 1 | Your memory is fine. No app is named, so there is no Quit button |
| 2 | Your memory is getting full, and the three that use the most |
| 4 | Your memory is full, and the three that use the most |
| Anything else, or an error | macOS didn't give me an answer. Activity Monitor draws it green, and Wholdit must not |

- **Swap** is only mentioned when the memory is fine, to say that it's normal. Never say that it harms the Mac.
- One sample is enough, because memory is an amount. A line that can't be read means no list, but the pressure still counts.
- Helpers count for their app (`AppSums`, shared with case 12). Sizes are in GB of 1024 MB, like in Activity Monitor. **Never as a share:** compressed memory counts in full, so all sizes together can be more than the Mac has.
- The biggest isn't "to blame", so nobody is picked. A click on a row opens that app, with **Show** and **Quit**. Tools and parts of macOS have no button.
- After quitting, ask once a second for up to 10 seconds, because macOS takes a moment to go back. "Your memory is fine again" only when macOS says so. Otherwise: "…has closed, but that wasn't enough", or "That helped, but it isn't enough yet" when it went from 4 to 2.
- It looks only when someone opens the card or presses **Check Again**. Nothing watches in the background, and nothing warns.
- Never a button that "cleans" memory, and no score: macOS does that better by itself, and quitting what isn't needed is the only honest help.

## Web pages inside apps

Safari and apps with web pages in them play and draw through `com.apple.WebKit.GPU`, a macOS helper started by `launchd`. macOS names it after its app: "Safari Graphics and Media". The name counts when it starts with the name of exactly one running app, the longest that fits. Otherwise it's "A web page".
