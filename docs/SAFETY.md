# Safety

Wholdit closes other people's apps. One lost document costs more trust than a hundred successful ejects can earn. Every rule here needs a test.

## The ladder

Always start at the lowest step that could work.

| Step | Action | Needs |
|---|---|---|
| 0 | Wait and retry | Nothing |
| 1 | Show the user the window to close | A click |
| 2 | Ask the app to quit: `NSRunningApplication.terminate()` | A click |
| 3 | For a process that isn't an app, or an invisible copy of one: `SIGTERM` | A click |
| 4 | Force quit: `forceTerminate()` or `SIGKILL` | Steps 2–3 tried, 10 seconds passed, and a second confirmation |

- `terminate()` returning `true` means the request was sent, not that the app quit. Watch for the real exit.
- **An invisible copy** (started with `--headless`) says `true` to `terminate()` and goes on running. It has no window and nothing to save, so it gets `SIGTERM`, which is still a request. It must never be mixed up with the normal copy of the same app: `ProcessResolver` picks the copy itself, not "the one that runs".
- An app that hasn't quit may be showing "Save changes?". Say: "Word may be asking you to save. Check its window." Offer **Show Word** before **Force Quit…**.
- Never force automatically, and never put **Force Quit…** on the default button or the Return key.
- Force quit text: "Force quit Word? Unsaved changes will be lost."

## Removing a dot

An app that macOS closed can still have its dot in the Dock. No program is left, so nothing can be asked to quit. Wholdit opens the app hidden, in the background, and asks that copy to quit (step 2).

- Only when the old PID is gone and no other copy of the app runs. Otherwise the dot is right.
- If the user goes to the app in that moment, leave it open.
- Never force. If it stays, say so, and say how to do it by hand.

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
- Docker, OrbStack, Colima, Lima, Podman and Rancher Desktop engine processes

User-started tools in `/bin` and `/usr/bin` (`zsh`, `python3`) are not protected by path, but shells follow the "Show Terminal" rule.

`ProcessGuard` in `WholditKit` enforces this. `ProcessActions` must call it itself, so a UI bug can't get around it. Resolve symlinks in the path before comparing.

## Drives

- "Check with Wholdit" in Finder asks before it ejects a drive. Only a drop or the **Eject** button ejects right away.
- Never force an eject in v1. Don't offer it as a fallback.
- Never say "Safe to unplug" on a timeout, a guess, or because the volume disappeared from a list.
- If another program ejected it, say "Safe to unplug" only when macOS reported the release while the hardware was still there, and nothing else on that disk is mounted.
- A volume that is off the list isn't enough. If a program keeps macOS from letting go of the disk itself, ask again politely for a few seconds, for every layer of the disk, and then say "Don't unplug it yet".
- If the drive vanished because someone pulled it out, say so plainly.
- Name every volume on the disk that will eject.

## Files

- Wholdit never deletes, moves or renames a user's file. It copies files only for "Make It Work on Both", see below.
- Unlock changes only the user lock flag. No `chmod`, `chown` or ACL edits.
- Never follow symlinks when changing a flag.
- Unlocking more than one item needs a confirmation with the count. `FileActions` refuses without it.
- Check that the same item (device and inode) is still at that path before unlocking.

## Changing the format of a drive

Erasing is the one step that can lose everything. Wholdit never does it, and has no code for it. It only decides when the user may be sent to Disk Utility.

```mermaid
flowchart TD
    A["Copy everything to your Mac"] --> B{"Is every byte<br>the same?"}
    B -->|No| X["Stop. The drive<br>stays as it is"]
    B -->|Yes| C["Look once more:<br>did anything change?"]
    C -->|"Something new"| A
    C -->|No| D["<b>You</b> erase the drive<br>in Disk Utility"]
    D --> E["Copy everything back"]
    E --> F{"Is every byte<br>the same?"}
    F -->|Yes| G(["Works on Mac and Windows"])
    F -->|No| H["Say what is missing.<br>The copy is still there"]

    classDef good fill:#0F766E,stroke:#0F766E,color:#FFFFFF
    classDef step fill:#F1F5F9,stroke:#64748B,color:#0F172A
    classDef care fill:#FFEDD5,stroke:#C2410C,color:#431407
    class G good
    class A,B,C,E,F step
    class D,X,H care
```

- Copy first. Then read both sides again and compare every byte, every link and every tag. One difference, and there is no way on to the erase.
- Refuse before the copy: the startup disk, internal disks, network drives, Time Machine, and any disk with a second part, mounted or not.
- Refuse a folder on the same disk. The copy would be erased, too.
- Right before opening Disk Utility, compare the drive and the copy with what was copied. Anything new means a new copy.
- Copy back only to an empty drive with exactly the same size, when the original is gone, and only after a click.
- Every file is made with `O_EXCL`, so nothing can be written over. The only thing the copier removes is its own half-written file.
- Until the copy is whole, its folder is called "(not finished)".
- The copy on the Mac stays, always. The user deletes it.
- Say what is not in the copy: what lies in the drive's Trash.

## Honest wording

| Situation | Say | Don't say |
|---|---|---|
| Nothing found, still blocked | "Something is using this, but macOS won't show me what." | "No problems found" |
| Scan timed out | "This is taking too long. I checked part of it." | "Nothing is using it" |
| Quit request sent | "Asked VLC to quit…" | "VLC closed" |
| Likely, not certain | "May be…" | A flat statement |

## Privacy

- **Going online:** only `UpdateCheck.swift` does, and only to ask Wholdit's website for the newest version number. Once a day at most, or when someone presses **Check Now**. After a failed try, again after an hour at the earliest.
  - It sends no cookies, no identifiers, no version, and not the Mac's languages. The server still sees an internet address, as with any website, so never write "sends nothing at all".
  - The answer is a stranger until proven otherwise: at most 1 KB, only a plain version number is used, and redirects are refused. The address that **Get It** opens is written in the app and never comes from the answer.
  - Wholdit never downloads or installs a new version. A failed check is never "This is the newest version".
  - Switched off means no daily check. The app works the same without the internet.
- Don't log file names or paths in release builds. Mark them `.private` in `Logger`.
- "Copy report" (for bug reports) replaces the home folder with `~` and shows the text before copying.
- **Sound:** Wholdit learns which program uses the speakers, never what is playing. From the system log it reads only two kinds of lines: who asked for a short sound, and which app showed a notification. Not the text of notifications. Nothing is saved.
- **Camera, microphone and screen:** Wholdit never opens a camera or a microphone, and never captures the screen. It reads one kind of line in the system log, where macOS notes which app its coloured dots stand for, and asks each camera whether it is in use. The list lives in memory for a day at most and is gone when Wholdit quits.
- **Shortcuts:** Wholdit asks macOS whether typing is hidden at the moment, and by which program. It can't see what is typed. It asks only while its window is open, and keeps nothing.
- **Internet use:** Wholdit asks macOS how many bytes each program moved in 5 seconds, never where to. No addresses and no websites, and nothing is kept once the card is closed. Wholdit itself sends nothing for this.
- **Hot or loud:** Wholdit asks macOS how busy each program keeps the processor for 5 seconds, and nothing else about it. Nothing is kept once the card is closed.
- **Memory:** Wholdit asks macOS how much memory each program has, never what is in it. Nothing is kept once the card is closed.
- **Browser windows:** with the Accessibility permission, Wholdit remembers which windows a supported browser has, so that it finds them from another desktop. Only a reference in memory: no names, and nothing is read from them until the rule below allows it.
- **Browser tabs:** only with the Accessibility permission, only while the window is open, and only in a browser that uses the speakers at that moment. Wholdit reads the names of its tabs and the buttons on them. It never goes into a web page, and tab names are never logged or saved.
- **Windows:** to find apps without one, Wholdit asks macOS which program each window belongs to and where it is. Never its title or its content.
- **Coming to the front:** Wholdit asks macOS how many seconds ago the last click and key press were, and how many key presses there were in total. It can't learn which keys. The list of apps lives in memory for an hour and is gone when Wholdit quits

- **The Trash:** to find what is open in it, Wholdit goes through the list of all files that the user's apps have open. It keeps only those in the Trash. The rest is never shown or saved.

## Browser tabs

- Act only on the exact browser process that was found playing, and check its identity before every look.
- Before pressing a button, check that it is still the same tab, with the same title, and still playing.
- Press only buttons that are known by name in the browser's own language table. Never the nearest one that might fit.
- The play/pause key goes to whichever player macOS picks. Send it only when this tab is the only thing playing. If something else starts instead, send it again to undo that.
- A page may ask "Leave site?". That is the user's decision. Say that the tab is still open.
- Quitting the browser follows the same rules as quitting any other app: ask, wait, and force only as a separate choice.

## Where each rule lives

Reviewed for 0.5.0 on 26 December 2026. All paths are in `WholditKit/`. When you change one of these files, check its row.

| Rule | Code | Test |
|---|---|---|
| Ask, wait ten seconds, confirm, then force | `ProcessActions.forceQuit` | `forceNeedsAPoliteAttemptTenSecondsAndAConfirmation`, `aReusedPIDDoesNotInheritThePoliteAttempt` |
| Force is offered only after waiting | `waitThroughStages`, `DriveModel`, `FileModel`, `PortModel`, `SleepModel`, `SoundModel`, `FocusModel`, `HiddenModel`, `SensorModel`, `ShortcutModel`, `NetModel`, `HeatModel`, `MemoryModel` | `waitsForAnAppThatIsAskingToSaveAndOffersForceOnlyLast`, `forceComesOnlyAfterWaiting`, `forceIsOnlyPossibleAfterWaiting`, `quittingAsksFirstAndForcesOnlyWhenTold` |
| "Your camera is off" only after a look that worked, and never a button when several copies run | `SensorModel`, `SensorInspector` | `comingBackOrNoAnswerIsNotSuccess`, `noAnswerIsNotNobody`, `withSeveralCopiesNothingCanBeQuit` |
| No app is blamed for blocked shortcuts without proof | `SecureInputRule`, `ShortcutModel.look` | `stuckOnlyAfterTenSecondsBehindAnotherApp`, `macOS27NamesWhoeverIsInFrontAndNobodyIsBlamedForIt`, `whatGoesOffLaterWasNotTheAppInFront` |
| "Nothing is blocking your shortcuts any more" only after a look that saw it off | `ShortcutModel.verify` | `stillOnAfterwardsIsNoSuccessAndTheNextOneIsNamed` |
| The internet is measured only when asked, one at a time, and it ends with the card | `NetModel` | `nothingIsMeasuredUnlessAsked`, `closingTheCardOrTheWindowStopsIt`, `onlyOneRunsAtATime` |
| No answer is never "Your internet is quiet" | `NetInspector.look`, `Nettop.parse` | `noAnswerIsNotQuiet`, `aMacThatSleptInBetweenIsNoAnswer`, `anythingElseIsNoAnswer` |
| Parts of macOS that use the internet have no button | `NetService`, `ProcessGuard` | `macOSItselfIsPutInPlainWordsAndNeverQuit` |
| The processor is measured only when asked, one at a time, and it ends with the card | `HeatModel` | `nothingIsMeasuredUnlessAsked`, `closingTheCardOrTheWindowStopsIt`, `onlyOneRunsAtATime` |
| No app is blamed for work that macOS doesn't show | `HeatReport` | `manyShortProgramsAreNotBlamedOnTheFirstInTheList`, `noAnswerIsNotQuiet`, `aNameCannotMakeUpALine` |
| Parts of macOS and tools that work hard have no button | `HeatUse.quitTarget`, `ProcessGuard` | `macOSIsPutInPlainWordsAndNeverGetsAQuitButton`, `aToolIsNamedButLeftToThePersonWhoStartedIt`, `anyoneCanNameAProgramMds` |
| "Has closed" only when it doesn't run again | `HeatInspector.cameBack` | `comingBackIsNoSuccessEvenWhenItRests` |
| The memory is called fine only when macOS says so, never because of swap or a missing answer | `MemoryPressure`, `MemoryReport` | `onlyThreeNumbersAreAnAnswer`, `swapNeverDecidesAnything`, `noAnswerIsNeverFine` |
| "Fine again" only after a new answer, and not when the app is back | `MemoryModel.verify` | `fineAgainIsOnlySaidWhenMacOSSaysIt`, `stillFullIsSaidAndTheNextOnesAreNamed`, `noAnswerAfterwardsIsNoSuccess`, `comingBackIsNoSuccess` |
| Only apps can be quit for their memory | `MemoryUse.quitTarget`, `ProcessGuard` | `macOSNeverGetsAQuitButton`, `highNamesTheThreeBiggestWithTheirHelpers` |
| Identity is read again right before a signal | `ProcessActions.check` | `anyChangeInIdentityBlocksTheSignal`, `identityChangeStartsOver` |
| Protected processes, other users, PID 0 and 1, Wholdit itself | `ProcessGuard`, called by `ProcessActions` | `protectedIsRefusedByActionsThemselves`, `specialPIDsAreRefused`, `otherUsersAreRefused`, `symlinkToAProtectedPlaceIsRefused` |
| An invisible copy is never mixed up with the normal one | `ProcessResolver.owner`, `BlockerBuilder` | `anInvisibleCopyIsNeverMistakenForTheNormalOne`, `aPortNamesTheCopyThatHoldsIt`, `bothCopiesAreListedAndEachIsClosedByItself` |
| It is asked with `SIGTERM`, and force still comes last | `ProcessActions.check` | `anInvisibleCopyIsAskedInTheWayItListensTo`, `aRealInvisibleCopyIsFoundAndClosed` |
| A dot is removed only for an app without a program, and never by force | `ProcessActions.removeDot`, `HiddenInspector.look` | `aDotIsRemovedByOpeningTheAppOutOfSightAndQuittingThatCopy`, `aDotThatBelongsToARunningCopyIsNotListed`, `aRemovedDotLeavesTheListAndAStubbornOneIsExplained` |
| Helpers are never ended by themselves, but an app that is closing in the background can be asked again | `BackgroundedApp.isWholeApp`, `ProcessActions.check` | `helpersStayHelpers`, `anAppThatWentToTheBackgroundIsStillThatApp`, `shellsAndAppHelpersAreNotSignalled` |
| Containers and shells are explained, never quit | `ProcessActions.check`, `PortInspector` | `containersAreExplainedAndNeverQuit`, `theColimaTunnelIsRefusedByTheActionsToo`, `shellsAndAppHelpersAreNotSignalled` |
| Never the startup or an internal disk | `VolumeRules.mayEject`, called by `VolumeActions` | `startupAndInternalDisksAreNeverOffered` |
| Never force an eject | No code for it: `VolumeActions` has no such option | Review |
| "Safe to unplug" only after macOS confirms | `DriveModel.tryEject`, `EjectWatcher` | `failuresNeverLookSafe`, `pulledOutIsNeverCalledSafe`, `releasedDuringOurOwnEjectIsNotSafeYet`, `aRefusalAtTheLastStepIsTriedAgainAndNeverLooksFree` |
| Ejects started elsewhere are only looked at | `DriveModel.look` | `failedEjectElsewhereNamesTheHolder` |
| Every volume that ejects is named | `VolumeRules.sharing` | `siblingsAreNamedBeforeAnythingEjects`, `namesTheVolumeThatIsStuckAndTheOnesThatEjectToo` |
| Never delete, move or rename a user's file | `lchflags` in `FileActions` is the only change to one. `DriveCopier` removes and renames only what it made itself | `leavesTheOriginalAlone`, `neverWritesOverSomething` |
| No erase before a whole, compared copy | `FormatModel.save`, `prepareToErase` | `anIncompleteCopyNeverLeadsToErasing`, `noticesNewFilesBeforeErasing`, `noticesThatTheCopyIsGone`, `saysWhatItCouldNotRead`, `noticesACopyThatIsDifferent`, `warnsBeforeAnythingCanGetLost` |
| Disks that hold more are refused | `FormatModel.refusal`, `RealDiskFacts` | `refusesDisksThatHoldMore`, `seesASecondPart` |
| Copy back only to the same, empty drive | `FormatModel.erased`, `copyBack` | `anotherEmptyDriveIsNotIt`, `neverCopiesOntoADriveWithFiles` |
| Erasing | No code for it: Wholdit only opens Disk Utility | Review |
| Unlock changes one flag, on the same item, never through a link | `FileActions` | `otherFlagsAndPermissionsStay`, `somethingElseAtThatPathIsLeftAlone`, `unlockingALinkNeverChangesItsTarget` |
| Several unlocks need a confirmation | `FileActions` | `severalUnlocksAskFirst` |
| "Your Mac can sleep again" only when nothing is left | `SleepReport.canSleep`, `SleepModel.verify` | `othersThatStillKeepItAwakeAreNamed`, `comingBackIsNotSuccess`, `noAnswerAfterwardsIsNotSuccess`, `noAnswerIsNotNobody` |
| A tab is named only when the browser says that it plays | `TabLabel.read`, `BrowserTabs.current` | `wordsInATitleAreNotAnAnswer`, `everyLanguageIsRead`, `aTabThatCannotBeFoundIsNotInvented` |
| The play key never leaves another player running | `SoundModel.canPause`, `pauseOrMute` | `pauseIsOnlyForTheOnlySound`, `aPlayerThatWasStartedByMistakeIsStoppedAgain`, `anotherTabThatWokeUpIsStoppedAgain` |
| "Paused", "Muted" and "Tab closed" only after checking | `BrowserTabs`, `SoundModel.stop` | `nothingIsClaimedThatDidNotHappen` |
| No look at tabs without permission | `SoundModel.updateTabs`, `open` | `theListNamesTheTab`, `permissionIsAskedOnTheCardAndNoticed` |
| No app is blamed for what the user did | `FocusRules.verdict`, `FocusModel.judge` | `aClickOrAShortcutBeforeItMeansTheUserDidIt`, `inputThatIsCountedLateStillCounts`, `anAppThatIsStillOpeningWasProbablyOpenedByTheUser`, `theNextAppAfterOneClosedIsNoThief` |
| No shell strings, file names are hostile | `CommandRunner`, `Sentences.clean` | `argumentsAreNotInterpreted`, `hostilePathStaysOneArgumentAfterTheSeparator`, `hostileNamesCantAddLines`, `strangeNames` |
| A scan that failed is never "nothing found" | `LsofScanner`, `PortProbe` | `exitOneWithErrorIsNotNothing`, `silentToolsNeverMakeABusyPortFree`, `aPartialCheckIsNeverCalledFree` |
| Only one file goes online, and only to the website | `UpdateCheck` | `onlyOneFileGoesOnline`, `onlyTheWebsite`, `theRequestSaysNothingAboutThePerson`. `PortProbe` opens a socket only to ask macOS whether a port is free, and never connects |
| At most once a day, and never while switched off | `UpdateModel.checkIfDue` | `asksByItselfOnlyOnceADay`, `switchedOffMeansOffline`, `switchingItOffWhileItAsksCounts` |
| An answer from the internet is only ever a version number | `AppVersion` | `anythingElseIsNoVersion`, `theAnswerIsOneSmallFile`, `aFailedCheckIsNeverUpToDate` |
| No names or paths in logs | There is no logging at all | Review |

"Copy report" isn't built, so its privacy rule has nothing to apply to yet.

## Required tests

- [x] Every protected name and path is refused by `ProcessActions` directly
- [x] Safari and Preview are allowed
- [x] Another user's process is refused
- [x] A changed start time, path or user blocks the signal
- [x] Force without an earlier polite attempt is refused
- [x] Force before 10 seconds is refused
- [x] Unlocking a symlink never changes its target
- [x] A failed eject can never lead to the "safe" state
