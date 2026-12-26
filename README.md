<div align="center">

# Wholdit

**Your Mac says it's "in use". Wholdit tells you by what.**

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/demo-dark.webp"><img src="docs/images/demo-light.webp" width="640" alt="A click on Eject in Wholdit. It says: Preview is holding SANDISK 64, it has Notes.pdf open. A click on Quit Preview and Eject, and Plunk the plunger pulls the Preview icon off the drive. Wholdit says: Safe to unplug."></picture>

![macOS 14 or later](https://img.shields.io/badge/macOS-14_or_later-0F766E)
![Apple Silicon and Intel](https://img.shields.io/badge/Apple_Silicon_%2B_Intel-0F766E)
![Swift 6](https://img.shields.io/badge/Swift-6-0F766E)
![No network calls](https://img.shields.io/badge/network_calls-none-0F766E)
[![MIT license](https://img.shields.io/badge/license-MIT-0F766E)](LICENSE)

[What it does](#what-it-does) · [How it works](#how-it-works) · [Safety](#careful-by-design) · [Permissions](#permissions-and-privacy) · [Install](#install) · [For developers](#for-developers) · [Questions](#questions)

</div>

> [!NOTE]
> **Not released yet.** The app works, but there is no download so far. You can [build it yourself](#install) in a few minutes.

Wholdit is a free, open-source menu bar app. Give it the thing that's stuck. It names what is holding it, in plain English, and offers one safe fix.

## What it does

| When… | macOS says | Wholdit says | And offers |
|---|---|---|---|
| **a drive won't eject** | "One or more programs may be using it" | "VLC is holding SANDISK 64" and the open file | **Quit VLC and Eject** |
| **a file won't delete** | "The item is in use" or nothing useful | Open in an app, locked, no permission, or protected by macOS | **Quit**, **Unlock**, or an explanation |
| **the Trash won't empty** | "It's in use" | The app that has something in it open | **Quit** that app |
| **a port is taken** | `EADDRINUSE` | "Node is using port 3000", from `jewellery-app` | **Free Port 3000** |
| **your Mac won't sleep** | Nothing | Every app that keeps it awake, and for how long | **Quit** the one you choose |
| **something made a sound** | Nothing | The app, and in Brave and Chrome the tab | **Pause**, **Mute**, **Close Tab**, or its notification settings |
| **something stole your cursor** | Nothing | The app that jumped to the front, and how often | **Quit** or **Show** |
| **a drive works only on Mac, or only on Windows** | "The disk is read-only", or nothing | Where it works, and why | **Make It Work on Both…**, without losing your files |

Every answer looks the same: the stuck thing, the icon of what is holding it, and Plunk the plunger, who pulls it off. One headline names the holder. One main button fixes it. Everything else is in the **…** menu.

### One small window

<table>
<tr>
<td width="50%" valign="middle">
<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/start-dark.png"><img src="docs/images/start-light.png" alt="The start screen of Wholdit. It lists a drive with an Eject button, an app that keeps the Mac awake, an app that uses the speakers, a notification, and the ports in use."></picture>
</td>
<td width="50%" valign="middle">

**It shows only what is happening now.** Drives you can eject, apps that keep your Mac awake, sounds, apps that jumped to the front, and ports in use. Nothing going on? Then there's nothing to read.

**Drop anything on it.** A drive, a file or a folder. Or press **choose…**, if you don't like dragging.

**It feels at home.** It follows light and dark mode, and on macOS 26 and later the window is real Liquid Glass. It respects Reduce Motion and Increase Contrast.

</td>
</tr>
</table>

### Drives that won't eject

Press **Eject** in Wholdit, or eject in Finder like you always do. If macOS refuses, Wholdit opens by itself and tells you who is holding the drive and which file is open. "Safe to unplug" appears only after macOS has confirmed it.

### Drives that work on Mac, but not on Windows

A drive made for the Mac looks broken on a Windows PC, and a Mac can only read a drive made for Windows. The cure is another format, but changing it erases everything. So Wholdit saves your files first:

<table>
<tr>
<td width="50%" valign="top">
<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/format-dark.png"><img src="docs/images/format-light.png" alt="Wholdit says that Windows can't open SANDISK 64, and shows the plan: copy everything to the Mac, erase the drive in Disk Utility, copy everything back."></picture>
</td>
<td width="50%" valign="top">
<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/erase-dark.png"><img src="docs/images/erase-light.png" alt="Wholdit says that 1,204 files are safe on this Mac, and shows the steps for erasing the drive in Disk Utility."></picture>
</td>
</tr>
</table>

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

Wholdit never erases a drive itself, and it never deletes the copy on your Mac. It refuses Time Machine drives, and disks that hold more than one volume.

### Files, and the Trash

Drop a file on Wholdit, or right-click it in Finder and choose **Check with Wholdit**. It finds the real reason, because each one needs a different fix. For the Trash, choose **Check the Trash** in the **…** menu. Wholdit removes what's in the way. It never deletes the file for you.

### Ports in use

See which project is using a port and free it without a Terminal command. If something starts it again, Wholdit says so instead of claiming success.

<table>
<tr>
<td width="50%" valign="top">
<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/file-dark.png"><img src="docs/images/file-light.png" alt="Wholdit says that Notes.pdf is locked, and offers to unlock it."></picture>
</td>
<td width="50%" valign="top">
<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/port-dark.png"><img src="docs/images/port-light.png" alt="Wholdit says that Node is using port 3000, from the project jewellery-app, and offers to free the port."></picture>
</td>
</tr>
</table>

### A Mac that won't sleep

Battery empty in the morning? Wholdit lists every app that is keeping your Mac awake and for how long, and lets you quit it.

### A sound from nowhere

*Ding.* What was that? Wholdit lists which app just made a sound, and takes you straight to its notification settings if it was a notification. Is it one of your forty browser tabs? In Brave and Chrome, Wholdit names the tab, so you can pause, mute or close just that one.

<table>
<tr>
<td width="50%" valign="top">
<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/awake-dark.png"><img src="docs/images/awake-light.png" alt="Wholdit says that Photo Booth has kept the Mac awake for 5 days, and offers to quit it."></picture>
</td>
<td width="50%" valign="top">
<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/tab-dark.png"><img src="docs/images/tab-light.png" alt="Wholdit names the tab in Google Chrome that is playing, and offers to pause it."></picture>
</td>
</tr>
</table>

### Something stole your cursor

You're typing, and suddenly the words go nowhere, because another app came to the front. Wholdit names it and tells you how often it did that in the last hour. It lists an app only when you didn't click it, switch to it or open it yourself.

## How it works

You bring something stuck, or macOS refuses an eject. Wholdit looks, explains, and checks again after every fix before it says that it worked.

```mermaid
flowchart TD
    A(["Something is stuck"]) --> B["Look for the reason"]
    B --> C{"What did it find?"}
    C -->|"An app you can quit"| D["Name the app<br>and what it has open"]
    C -->|"A locked file"| E["Offer to unlock it"]
    C -->|"macOS, a container<br>or another user"| F["Explain what to do.<br>No quit button"]
    C -->|"It couldn't tell"| G["Say so.<br>Never guess"]
    D --> H["You press the button"]
    E --> H
    H --> I["Do that one thing"]
    I --> J{"Look again:<br>is it free?"}
    J -->|Yes| K(["Free, or safe to unplug"])
    J -->|"No, or it came back"| B

    classDef start fill:#0F766E,stroke:#0F766E,color:#FFFFFF
    classDef step fill:#F1F5F9,stroke:#64748B,color:#0F172A
    classDef stop fill:#FFEDD5,stroke:#C2410C,color:#431407
    class A,K start
    class B,C,D,E,H,I,J step
    class F,G stop
```

### When you eject in Finder

Wholdit doesn't have to be open for this, only running in the menu bar.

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

### Where the answers come from

Wholdit uses only what macOS already knows, and reads it from the original source.

| Question | Source |
|---|---|
| Who has a file, a drive or something in the Trash open? | `lsof`, which ships with macOS |
| Why won't a file delete? | Its lock, its permissions, and the folder it's in |
| Who uses a port? | `lsof`, plus a check whether macOS would hand the port out |
| Who keeps the Mac awake? | The power management list in IOKit |
| Who used the speakers? | Core Audio, and the system log for beeps and notifications |
| Which tab is playing? | The tab's own label, as VoiceOver would read it |
| Where does a drive work? | Its format, as macOS reports it |
| Who jumped to the front? | macOS's news about the front app, and the time of your last click and key press |

What we learned about each of these on a real Mac, including what didn't work, is in [docs/FINDINGS.md](docs/FINDINGS.md).

## Careful by design

An app that closes other apps has to earn your trust. This is the only way anything ever gets closed:

```mermaid
stateDiagram-v2
    direction TB
    state "Name what holds it" as Found
    state "Check that it's still the same program" as Same
    state "Ask it to quit, the normal way" as Asked
    state "It may be asking you to save" as Saving
    state "Offer Force Quit…, as a separate choice" as Offer
    state "Are you sure? Unsaved changes will be lost" as Sure
    state "Force quit" as Force
    state "Look again" as Again
    [*] --> Found
    Found --> Same: You press Quit
    Same --> Found: It changed, so nothing is sent
    Same --> Asked
    Asked --> Again: It closed
    Asked --> Saving: No answer after 3 seconds
    Saving --> Again: You saved, and it closed
    Saving --> Offer: Still open after about 10 seconds
    Offer --> Again: It closed after all
    Offer --> Sure: You choose Force Quit…
    Sure --> Offer: Keep Waiting
    Sure --> Force: You confirm
    Force --> Again
    Again --> [*]
```

- **It asks first.** Apps quit the normal way, so you can still save your work.
- **Force quit is a last resort.** It never happens by itself, and it's never what the Return key does.
- **It never deletes your files, and never erases a drive.** That is up to you.
- **It leaves macOS alone.** Finder, system processes, containers and other users' programs are off limits.
- **It doesn't guess.** If it can't find the answer, it tells you. A wrong name is worse than no name.
- **It checks twice.** Numbers of closed programs get reused, so Wholdit reads again who it is right before it acts.

Every one of these rules is written down and tied to code and tests in [docs/SAFETY.md](docs/SAFETY.md).

## Permissions and privacy

Wholdit needs nothing from you to start. macOS may ask before it looks at a drive or file you gave it, and one feature needs a permission, only when you use it.

| Permission | Needed? | What for |
|---|---|---|
| Accessibility | Optional | Naming and stopping a single browser tab. Asked for when you open the card of a browser that is playing, never at launch |
| Removable drives, Desktop, Documents, Downloads | macOS may ask once | Looking at the drive or file you gave it, and copying a drive when you ask for that |
| Full Disk Access | No | Never asked for |
| Microphone | No | It learns **who** used the speakers, never what was played |
| Input Monitoring | No | It learns **when** you last pressed a key, never which one |
| Admin password | No | It tells you what it couldn't check instead |

- **It never goes online.** No accounts, no analytics, no update checks.
- **It never looks into your web pages.** With your permission it reads the names of tabs, and only in a browser that is making a sound.
- **It keeps no history.** What it saw is gone when you quit it. It remembers only its settings.

## Install

There will be a download with the first release. Until then, you can build it. You need a Mac with [Xcode](https://apps.apple.com/app/xcode/id497799835) and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
git clone https://github.com/shreyascode11/Wholdit.git
cd Wholdit
scripts/build-app.sh
open build/Build/Products/Debug/Wholdit.app
```

Look for the plunger in your menu bar. Click it to open the window. Right-click it for **Settings…** and **Quit Wholdit**. If the menu bar is full and you can't see the plunger, open Wholdit again and its window appears.

The script signs the app with a certificate that it makes for your Mac only, in the folder `.signing`. That way a permission you give stays valid when you build again.

On its first start, Wholdit offers a practice file, so you can try it when nothing is stuck.

### Good to know

- Wholdit has to be running to notice an eject that you started in Finder. You can let it open when you log in, in its Settings.
- Without admin access, macOS hides what other users and some system processes have open. Wholdit says so when that happens.
- Changing where a drive works needs as much free space on your Mac as the files on the drive take. What lies in the drive's own Trash isn't copied.
- If Wholdit is switched on under Accessibility but still asks for it, the switch may belong to an older build. Select Wholdit in that list, click the minus button, and press **Give Permission…** again.
- Tabs are named in Brave, Chrome, Edge and Chromium, also in windows on other desktops. A second window that was on another desktop before Wholdit started is found once you have been there. Safari and Firefox are named as apps.
- A small floating panel can take your keyboard without macOS telling anyone. Wholdit can't see those.
- It can't be on the Mac App Store, because the App Store's sandbox doesn't let apps look at or quit other apps.

## For developers

Swift and SwiftUI, with AppKit for the menu bar icon, the window and drag and drop. No third-party code in the app.

All decisions live in `WholditKit`, a package without any windows. The app only draws the result and passes on clicks, so a mistake in a view can't get around a safety rule.

```mermaid
flowchart TD
    UI["<b>Wholdit</b>, the app<br>Menu bar icon, cards and Plunk"]
    subgraph Kit["WholditKit: all the logic, no windows"]
        Copy["<b>Copy</b><br>Every word people read"]
        Flow["<b>Flow</b><br>What the screen shows next"]
        Inspect["<b>Inspect</b><br>Turns facts into a reason"]
        Act["<b>Act</b><br>Quit, unlock, eject, copy"]
        Scan["<b>Scan</b><br>Runs lsof, walks folders"]
        Process["<b>Process</b><br>Names a program and<br>guards protected ones"]
    end
    Mac(["macOS"])
    UI <-->|"clicks in, state out"| Flow
    Copy --> UI
    Flow --> Inspect
    Flow --> Act
    Inspect --> Scan
    Inspect --> Process
    Act -->|"checks first"| Process
    Scan --> Mac
    Process --> Mac
    Act --> Mac

    classDef app fill:#0F766E,stroke:#0F766E,color:#FFFFFF
    classDef kit fill:#F1F5F9,stroke:#64748B,color:#0F172A
    classDef guard fill:#FFEDD5,stroke:#C2410C,color:#431407
    class UI,Mac app
    class Flow,Inspect,Scan,Copy kit
    class Process,Act guard
    style Kit fill:none,stroke:#64748B
```

| Command | What it does |
|---|---|
| `scripts/test.sh` | Runs all tests in a few seconds, also without full Xcode |
| `WHOLDIT_DISK_TESTS=1 scripts/test.sh --filter FormatDiskTests` | Copies, erases and refills disk images that it makes itself |
| `scripts/build-app.sh` | Builds the app, signs it for this Mac and prints where it is |
| `scripts/release.sh --check` | Builds for both chip types and runs every release check |
| `<app>/Contents/MacOS/Wholdit --snapshots <folder>` | Draws every screen in light and dark, in a debug build |
| `<app>/Contents/MacOS/Wholdit --photos <folder>` | Photographs a few cards with real glass, in a debug build |

| Read | To learn |
|---|---|
| [ARCHITECTURE.md](docs/ARCHITECTURE.md) | How the code is organised, and why |
| [DETECTION.md](docs/DETECTION.md) | How each blocker is found |
| [SAFETY.md](docs/SAFETY.md) | What may be closed, and which test proves it |
| [FINDINGS.md](docs/FINDINGS.md) | What macOS really does, measured on a real Mac |
| [DESIGN.md](docs/DESIGN.md) | Plunk, colours, wording and motion |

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

<details>
<summary>Does it slow my Mac down?</summary>

It mostly waits. While its window is closed, it only listens for news from macOS: a failed eject, a sound, an app that comes to the front. The bigger checks run when you open the window or drop something.
</details>

<details>
<summary>Why a plunger?</summary>

That's Plunk. A plunger has one job: getting things unstuck.
</details>

## Help out

Bug reports from real Macs help the most. [CONTRIBUTING.md](CONTRIBUTING.md) explains how to report one, build the app and find your way around the code. Security problems go through [SECURITY.md](SECURITY.md).

## Thanks

To `lsof`, which ships with macOS and does the looking. If you want to see every open file on your Mac, try [Sloth](https://github.com/sveinbjornt/Sloth).

## License

[MIT](LICENSE)
