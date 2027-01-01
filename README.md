<div align="center">

# Wholdit

**Your Mac says it's "in use". Wholdit tells you by what.**

Wholdit is a free, open-source menu bar app for Mac.<br>It names the app that is holding your drive, file or port, and offers one safe fix.

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/demo-dark.webp"><img src="docs/images/demo-light.webp" width="640" alt="A click on Eject in Wholdit. It says: Preview is holding SANDISK 64, it has Notes.pdf open. A click on Quit Preview and Eject, and Plunk the plunger pulls the Preview icon off the drive. Wholdit says: Safe to unplug."></picture>

![macOS 12 or later](https://img.shields.io/badge/macOS-12_or_later-0F766E)
![Apple Silicon and Intel](https://img.shields.io/badge/Apple_Silicon_%2B_Intel-0F766E)
![No tracking](https://img.shields.io/badge/tracking-none-0F766E)
[![MIT license](https://img.shields.io/badge/license-MIT-0F766E)](LICENSE)

[Website](https://shreyascode11.github.io/Wholdit/) · [Download](#install) · [What it does](#what-it-does) · [Safety](#careful-by-design) · [Privacy](#private-by-design) · [Install](#install) · [How it works](#how-it-works) · [Questions](#questions)

</div>

"The disk wasn't ejected because one or more programs may be using it." Which programs? macOS doesn't say, so people close everything, restart, or just pull the drive out.

**Give the stuck thing to Wholdit.** It answers in plain English, with the button that fixes it. It also knows who fills your Mac's memory, who works it the hardest, who keeps it awake, who uses your camera, and who takes all of your internet.

## What it does

| When… | Wholdit tells you | And offers |
|---|---|---|
| **a drive won't eject** | "VLC is holding SANDISK 64", and which file is open | **Quit VLC and Eject** |
| **a file won't delete, or the Trash won't empty** | Open in an app, locked, no permission, or protected by macOS | **Quit**, **Unlock**, or an explanation |
| **a drive works only on Mac, or only on Windows** | Where it works, and why | **Make It Work on Both…**, without losing your files |
| **your Mac won't sleep** | Which apps keep it awake, and for how long | **Quit** the one you choose |
| **something made a sound** | Which app it was, and in Brave, Chrome and Edge which tab | **Pause**, **Mute**, **Show Tab** or **Close Tab** |
| **another app stole your cursor** | Which app jumped to the front, and how often | **Quit** or **Show** |
| **an app runs without a window** | Which one, and for how long, also an invisible copy of Chrome that a test or an AI tool left behind | **Quit** just that copy |
| **an app looks open, but isn't** | macOS closed it by itself, and left the dot in the Dock | **Remove Dot** |
| **your camera or microphone is on** | Which app uses it, or captures your screen, and since when | **Quit** it, then check that it's off |
| **your shortcuts stopped working** | Whether something hides your typing, as if you were entering a password. Which app, if macOS says so | How to free them, and **Quit** if the app is known |
| **your internet is slow** | Which app uses the most right now, and how much. Never which websites | **Show** or **Quit** |
| **your Mac is slow** | Whether its memory is full, by the same measure as Activity Monitor's colours, and the three apps that use the most | **Show** or **Quit**, then it checks whether that helped |
| **your Mac is hot or loud** | Which app works it the hardest right now, or that it's macOS itself, and why | **Show** or **Quit**, then it looks again |
| **a port is taken** (`EADDRINUSE`) | "Node is using port 3000", from `jewellery-app` | **Free Port 3000** |

<table>
<tr>
<td width="50%" valign="top"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/memory-dark.png"><img src="docs/images/memory-light.png" alt="Wholdit says that the memory is getting full, and lists what uses the most: Google Chrome with about 4.6 GB, Photos with about 1.9 GB, and the screen with about 610 MB."></picture></td>
<td width="50%" valign="top"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/heat-dark.png"><img src="docs/images/heat-light.png" alt="Wholdit says that Google Chrome is working the Mac the hardest right now, with about a third of the processor, and offers to show or quit it."></picture></td>
</tr>
<tr>
<td width="50%" valign="top"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/internet-dark.png"><img src="docs/images/internet-light.png" alt="Wholdit says that Safari is using the most internet, 4.2 MB down each second. Below it are iCloud, Music, Photos and Node with their speeds."></picture></td>
<td width="50%" valign="top"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/camera-dark.png"><img src="docs/images/camera-light.png" alt="Wholdit says that FaceTime is using the camera and microphone, for 14 minutes, and offers to quit it."></picture></td>
</tr>
<tr>
<td width="50%" valign="top"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/port-dark.png"><img src="docs/images/port-light.png" alt="Wholdit says that Node is using port 3000, from the project jewellery-app, and offers to free the port."></picture></td>
<td width="50%" valign="top"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/file-dark.png"><img src="docs/images/file-light.png" alt="Wholdit says that Notes.pdf is locked, and offers to unlock it."></picture></td>
</tr>
<tr>
<td width="50%" valign="top"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/tab-dark.png"><img src="docs/images/tab-light.png" alt="Wholdit names the tab in Google Chrome that is playing, and offers to pause it."></picture></td>
<td width="50%" valign="top"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/awake-dark.png"><img src="docs/images/awake-light.png" alt="Wholdit says that Photo Booth has kept the Mac awake for 5 days, and offers to quit it."></picture></td>
</tr>
</table>

### Use it your way

<table>
<tr>
<td width="50%" valign="middle">
<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/start-dark.png"><img src="docs/images/start-light.png" alt="The start screen of Wholdit. It lists a drive with an Eject button, an app that keeps the Mac awake, an app that uses the speakers, a notification, the ports in use, and Something else? for everything that can be asked."></picture>
</td>
<td width="50%" valign="middle">

- **Open it** from the menu bar. It shows only what is happening now.
- **Something else?** has the rest, such as slow internet, a slow or hot Mac, or shortcuts that stopped working.
- **Drop** a drive, file or folder on it, or press **choose…**
- **Right-click** in Finder and pick **Check with Wholdit**.
- **Do nothing.** Eject in Finder as always. If macOS refuses, Wholdit opens by itself with the answer.

It follows light and dark mode, and respects Reduce Motion and Increase Contrast.

</td>
</tr>
</table>

### A drive for Mac *and* Windows

<table>
<tr>
<td width="50%" valign="middle">

A drive made for the Mac looks broken on a Windows PC, and a Mac can only read a drive made for Windows. The cure is another format, but changing it erases everything.

So Wholdit **copies your files to your Mac first and compares every byte**. Then it guides you through the erase in Disk Utility, and copies everything back.

It never erases a drive itself, and it never deletes the copy.

</td>
<td width="50%" valign="middle">
<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/format-dark.png"><img src="docs/images/format-light.png" alt="Wholdit says that Windows can't open SANDISK 64, and shows the plan: copy everything to the Mac, erase the drive in Disk Utility, copy everything back."></picture>
</td>
</tr>
</table>

## Careful by design

An app that closes other apps has to earn your trust.

- **It asks first.** Apps quit the normal way, so you can still save your work.
- **Force quit is a last resort.** It never happens by itself, and it's never what the Return key does.
- **It never deletes your files, and never erases a drive.** That is up to you.
- **It leaves macOS alone.** Finder, system processes, containers and other users' programs are off limits.
- **It doesn't guess.** If it can't find the answer, it tells you. A wrong name is worse than no name.

This is the only way anything ever gets closed:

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

Every rule is written down and tied to code and tests in [docs/SAFETY.md](docs/SAFETY.md).

## Private by design

**Nothing about you or your Mac is sent anywhere.** No account and no analytics. Wholdit keeps no history either: what it saw is gone when you quit it.

It goes online for one thing: once a day it asks [its website](https://shreyascode11.github.io/Wholdit/version.json) for the newest version number. The request says only that it comes from Wholdit: no version, no cookies, nothing that identifies you. As with any website, the server sees your internet address. Wholdit never downloads or installs anything by itself, and you can switch this off in Settings. All of the code for it is in [one file](WholditKit/Sources/WholditKit/Update/UpdateCheck.swift).

It needs no permission to start. macOS may ask once before Wholdit looks at a drive or folder that you gave it.

| Permission | Needed? | Why |
|---|---|---|
| Accessibility | Optional | Only to name and stop a single browser tab. Asked for when you use that, never at launch |
| Full Disk Access, camera, microphone, admin password | No | Never asked for. Wholdit doesn't open your camera to see who uses it |

## Install

You need macOS 12 or later. Nobody has tried it on macOS 12, 13 or 14 yet. It runs on Apple Silicon and Intel.

1. [Download **Wholdit.dmg**](https://github.com/shreyascode11/Wholdit/releases/latest/download/Wholdit.dmg), open it, and drag Wholdit onto **Applications**.
2. Open Wholdit. macOS says **“Wholdit” Not Opened**. Click **Done**, not the blue **Move to Bin** (or **Move to Trash**), which throws Wholdit away.
3. Open **System Settings → Privacy & Security**, scroll to the bottom, click **Open Anyway**, and confirm. The button is there for about an hour after step 2. If it's gone, open Wholdit again first.

macOS remembers this, but may ask again for a new version. It warns you because Wholdit isn't registered with Apple, which costs $99 a year.

<details>
<summary>Don't want to trust a download? Build it yourself</summary>

You need [Xcode](https://apps.apple.com/app/xcode/id497799835) and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
git clone https://github.com/shreyascode11/Wholdit.git
cd Wholdit
open "$(scripts/build-app.sh | tail -1)"
```

</details>

Look for the plunger in your menu bar, and click it. On its first start, a short tour shows you around and offers a practice file, so you can try it when nothing is stuck.

- **Can't see the plunger?** The menu bar may be full. Open Wholdit again and its window appears.
- **To quit:** right-click the plunger and choose **Quit Wholdit**. To start it again, open the app like any other.
- **To have it always ready:** turn on **Open Wholdit when I log in** in its Settings.

<details>
<summary>Known limits</summary>

- Wholdit has to be running to notice an eject that you started in Finder. You can let it open at login, in its Settings.
- Without admin access, macOS hides what other users and some system processes have open. Wholdit says so when that happens.
- Tabs are named in Brave, Chrome, Edge and Chromium. Safari and Firefox are named as apps. A second browser window that was on another desktop before Wholdit started is found once you have been there.
- Changing where a drive works needs as much free space on your Mac as the files on the drive take. What lies in the drive's own Trash isn't copied.
- An app whose window is only hidden isn't listed under "Running without a window". From outside, that looks the same as a minimised window.
- macOS 27 doesn't say which app blocks your shortcuts. Wholdit then tells you that something does, and what helps.
- Internet use can include your home network. Behind a VPN, the VPN's own app is listed next to the app that really downloads.
- "Hot or Loud…" looks at the processor. It can't see the fans, the graphics chip, or many short programs in a row, as in a big build. Then it says so and blames nobody.
- "Memory…" goes by what macOS says about memory pressure. It can't make room by itself: only closing something does that. After you quit an app it measures again, and tells you if that wasn't enough.
- A small floating panel can take your keyboard without macOS telling anyone. Wholdit can't see those.
- If Wholdit is switched on under Accessibility but still asks for it, the switch may belong to an older build. Select Wholdit in that list, click the minus button, and press **Give Permission…** again.

</details>

## How it works

Wholdit uses only what macOS already knows, such as `lsof` for open files, Core Audio for sounds, and memory pressure for a slow Mac. After every fix it looks again before it says that it worked.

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

It's written in Swift and SwiftUI, with no third-party code in the app. All decisions live in `WholditKit`, a package without any windows, so they can be tested.

```bash
scripts/test.sh        # all tests, in a few seconds
scripts/build-app.sh   # builds the app and prints where it is
```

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

You can, and Wholdit uses it too. But then you have to read its output, know that "Google Chrome Helper" means Chrome, tell a locked file from an open one, and pick the right process to quit. Wholdit does that part. If you want to see every open file on your Mac, try [Sloth](https://github.com/sveinbjornt/Sloth).
</details>

<details>
<summary>Will I lose unsaved work?</summary>

Not from a normal quit: the app asks you to save, just as if you had quit it yourself, and Wholdit waits. A force quit can lose work. That's why it comes last, and why it says so.
</details>

<details>
<summary>Does it slow my Mac down?</summary>

It mostly waits. While its window is closed, it only listens for news from macOS: a failed eject, a sound, an app that comes to the front. The bigger checks run when you open the window or drop something, and the ones for memory, heat and internet only while you look at them.
</details>

<details>
<summary>Why isn't it on the Mac App Store?</summary>

The App Store's sandbox doesn't let apps look at or quit other apps, and that is what Wholdit is for.
</details>

<details>
<summary>Why a plunger?</summary>

That's Plunk. A plunger has one job: getting things unstuck.
</details>

## Help out

**Did Wholdit name the wrong thing?** That's the most important kind of bug. Please [report it](https://shreyascode11.github.io/Wholdit/#report). To change the code, start with [CONTRIBUTING.md](CONTRIBUTING.md). Security problems go through [SECURITY.md](SECURITY.md).

If Wholdit saved you a restart, a star helps other people find it.

---

<div align="center">

Made by [Shreyas](https://shreyas-portfolio-virid.vercel.app/) · [MIT license](LICENSE)

</div>
