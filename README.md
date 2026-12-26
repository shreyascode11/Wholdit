<div align="center">

# Wholdit

**Your Mac says it's "in use". Wholdit tells you by what.**

<img src="docs/images/demo.gif" width="560" alt="Wholdit says that QuickTime Player is holding USB STICK because lecture.mp4 is open. One click quits QuickTime Player, and Wholdit says: Safe to unplug.">

Free and open source, for macOS 14 or later

</div>

> **Not released yet.** The app works, but there is no download so far. You can [build it yourself](#build-it-yourself) in a few minutes.

## What it does

Wholdit lives in your menu bar. Give it the thing that's stuck. It names what is holding it, in plain English, and offers one safe fix.

### Drives that won't eject

Click **Eject** in Wholdit, or just eject in Finder like you always do. If macOS refuses, Wholdit opens and tells you who is holding the drive and which file is open.

### A Mac that won't sleep

Battery empty in the morning? Wholdit lists every app that is keeping your Mac awake and for how long, and lets you quit it.

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/awake-dark.png"><img src="docs/images/awake-light.png" width="340" alt="Wholdit says that Photo Booth has kept the Mac awake for 5 days, and offers to quit it."></picture>

### A sound from nowhere

*Ding.* What was that? Wholdit lists which app just made a sound, and takes you straight to its notification settings if it was a notification. It only asks macOS **who** used the speakers. It never listens.

Is it one of your forty browser tabs? In Brave and Chrome, Wholdit names the tab. **Pause** it, **close** it, or quit the browser. This part needs the Accessibility permission, and Wholdit asks for it only when you press **Stop…**. Everything else works without it.

### Something stole your cursor

You're typing, and suddenly the words go nowhere. Another app came to the front. Wholdit names it, tells you how often it did that in the last hour, and lets you quit it. It needs no permission: macOS tells it **when** you last pressed a key, never **which** one.

### Files that won't delete, and ports in use

<table>
<tr>
<td width="50%" valign="top">
<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/file-dark.png"><img src="docs/images/file-light.png" alt="Wholdit says that a file is locked and offers to unlock it."></picture>
</td>
<td width="50%" valign="top">
<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/port-dark.png"><img src="docs/images/port-light.png" alt="Wholdit says that port 3000 is held by Node, from jewellery-app, and offers to free it."></picture>
</td>
</tr>
<tr>
<td valign="top"><b>Files.</b> Open in an app, locked, no permission, or protected by macOS? Each one needs a different fix. Drop the file on Wholdit to find out which it is, or right-click it in Finder and choose <b>Check with Wholdit</b>. Trash won't empty? <b>Check the Trash</b> names the app that holds it.</td>
<td valign="top"><b>Ports.</b> See which project is using a port and free it without a Terminal command. If something starts it again, Wholdit says so.</td>
</tr>
</table>

## Careful by design

An app that closes other apps has to earn your trust.

- **It asks first.** Apps quit the normal way, so you can still save your work.
- **Force quit is a last resort.** It only appears after ten seconds without an answer, and you have to confirm it.
- **It never deletes your files.** It removes what's in the way. The deleting is up to you.
- **It leaves macOS alone.** Finder, system processes and other users' programs are off limits.
- **It never goes online.** No accounts, no analytics.
- **It never listens.** No microphone, and no sound is recorded.
- **It never sees what you type.** Only how long ago you last pressed a key or clicked, to tell your own doing from an app's.
- **It never looks into your web pages.** With your permission it reads the names of tabs, and only in a browser that is making a sound. Nothing is saved.
- **It doesn't guess.** If it can't find the answer, it tells you.

Every one of these rules is written down and tied to code and tests in [docs/SAFETY.md](docs/SAFETY.md).

## Install

There will be a download with the first release. Until then:

### Build it yourself

You need a Mac with [Xcode](https://apps.apple.com/app/xcode/id497799835) and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
git clone https://github.com/shreyascode11/Wholdit.git
cd Wholdit
scripts/build-app.sh
open build/Build/Products/Debug/Wholdit.app
```

Look for the plunger in your menu bar. If the menu bar is full and you can't see it, open Wholdit again and its window appears.

## Good to know

- Wholdit has to be running to notice an eject that you started in Finder. You can let it open when you log in, in its Settings.
- Without admin access, macOS hides what other users and some system processes have open. Wholdit says so when that happens.
- It can't be on the Mac App Store, because the App Store's sandbox doesn't let apps look at or quit other apps.

## Questions

<details>
<summary>Why not just use <code>lsof</code>?</summary>

You can, and Wholdit uses it too. But then you have to read its output, know that "Google Chrome Helper" means Chrome, tell a locked file from an open one, and pick the right process to quit. Wholdit does that part.
</details>

<details>
<summary>Will I lose unsaved work?</summary>

Not from a normal quit: the app asks you to save, just as if you had quit it yourself, and Wholdit waits. A force quit can lose work. That's why it comes last, and why it says so.
</details>

<details>
<summary>What if Wholdit names the wrong thing?</summary>

That's the most important kind of bug. Please <a href="https://github.com/shreyascode11/Wholdit/issues/new/choose">report it</a>.
</details>

## Help out

Bug reports from real Macs help the most. [CONTRIBUTING.md](CONTRIBUTING.md) explains how to report one, build the app and find your way around the code. Security problems go through [SECURITY.md](SECURITY.md).

## Thanks

To `lsof`, which ships with macOS and does the looking. If you want to see every open file on your Mac, try [Sloth](https://github.com/sveinbjornt/Sloth).

## License

[MIT](LICENSE)
