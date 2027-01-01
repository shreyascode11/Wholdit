# Changelog

## 0.11.0 (1 January 2027)

**New**
- **Why is my Mac hot or loud?** "Hot or Loud…" in the **…** menu, or "My Mac is hot or loud" under **Something else?**, watches for 5 seconds and names the app that works your Mac the hardest, with its share in plain words, such as "about a third of your Mac's processor". When it's a part of macOS, it says what that part is doing, such as indexing your files. If macOS doesn't show what is busy, Wholdit says so and blames nobody. It measures only while you have that card open.
- **Is my memory full?** "Memory…" in the **…** menu, or "My Mac is slow" under **Something else?**, tells you what macOS itself says: fine, getting full, or full. When it isn't fine, it names the three apps that use the most, with everything that belongs to them added up. After you quit one, it checks again and says honestly whether that was enough.
- After you quit an app in "Hot or Loud…", Wholdit looks again and tells you if it came back.

Thanks to Denys Bodrov, maker of MacFanOverride, for the idea, and for the tip that only the second sample of `top` counts.

## 0.10.1 (1 January 2027)

**Fixed**
- "Safe to unplug" could come too early. If a program objected at the very last moment, after the drive had left the desktop, Wholdit first said that something was blocking it, and on the next try that it was safe. Now it asks macOS again for a few seconds, and if the drive is still in use, it says so and names the program when macOS does.

## 0.10.0 (30 December 2026)

**New**
- **My shortcuts stopped working.** An app that thinks you're still typing a password hides the keyboard from all other apps, so text expanders and shortcut apps go quiet. "Shortcuts Not Working…" in the **…** menu tells whether that is the reason, and notices when it's over. macOS 27 doesn't say which app does it. Wholdit tells you that instead of blaming the wrong one.
- **Who's using my internet?** "Internet Use…" in the **…** menu watches for 5 seconds and names the app that uses the most, with up to 4 more. iCloud, macOS updates and Time Machine are named in plain words. Wholdit only sees how much each app moves, never websites or addresses, and it measures only while you have that card open. With a VPN on, it still names the app behind it.
- **Something else?** The last row on the first screen opens a list of everyday problems, such as "My internet is slow" or "Is my camera on?". Before, these checks were only in the **…** menu, where few people found them.

**Fixed**
- "I couldn't ask it to quit" for WhatsApp and similar apps, although they were already closing. They can take half a minute. Now you can ask again, and Force Quit works if they never finish.

## 0.9.0 (28 December 2026)

**New**
- **The light is on. Who's watching?** Wholdit names the app that uses your camera or microphone, or captures your screen, and since when. That is what the green, orange or purple dot in the menu bar stands for. One button quits the app, and then Wholdit checks that the camera is really off.
- "Camera, Microphone, Screen…" in the **…** menu answers at any time, also with "Nobody". It names what used them in the last 2 minutes, too.
- Wholdit never opens your camera or microphone for this, so it needs no permission. It reads what macOS writes down about its own dots.

**Fixed**
- An app that you quit leaves the first screen at once. Before, its sounds stayed for 2 minutes, and so did an app that had jumped to the front.
- Safari's icon could have a small arrow on it, like a shortcut.

## 0.8.0 (27 December 2026)

**New**
- Wholdit runs on macOS 12 and 13, too. Before, it needed macOS 14. On macOS 12 some things look a little simpler, and you add Wholdit to your login items yourself.
- **Remove Dot.** macOS closes some apps by itself, such as QuickTime Player or Preview, but keeps the dot under their icon in the Dock. Wholdit now shows them on its first screen and takes the dots away, one by one or all at once. For that it opens the app out of sight for a moment and quits it again.

**Fixed**
- Things that are over leave the list sooner. A sound stays for 2 minutes instead of 10. An app that jumped to the front and closed stays for 2 minutes instead of an hour, and one that did it only once for 10 minutes.
- On macOS 15, checking a file could end Wholdit.
- On macOS 15, Wholdit couldn't name who holds a port when it belongs to another user or to macOS.

## 0.7.0 (27 December 2026)

**New**
- "Running without a window" lists apps that are open although you can't see them, and quits the one you choose. That includes invisible copies of Chrome and other apps, which tests and AI tools start and sometimes leave behind. The normal way to quit doesn't close those, so Wholdit asks them in the way they listen to.
- It also names apps that macOS has already closed by itself, such as Preview, although the Dock can still show them as open.

**Fixed**
- When an invisible copy of an app held a port, a file or a drive, the button could quit the normal copy instead.
- Two copies of the same app are no longer shown as one when one of them is invisible.

## 0.6.0 (27 December 2026)

**New**
- Wholdit tells you when there is a new version, with a line at the bottom of the window. **Get It** opens the website. It never downloads or installs anything by itself.
- Settings has **Check Now**, and a switch to turn the daily check off.
- For this, Wholdit now goes online: once a day it asks its own website for the newest version number. It sends nothing about you or your Mac.

## 0.5.0 (27 December 2026)

The first version you can download.

**New**
- A new look. Every answer shows the stuck thing, the icon of what is holding it, and Plunk pulling it off. On macOS 26 and later, the window is real Liquid Glass.
- Drives that work on both Mac and Windows. Wholdit says where a drive works, copies your files to your Mac, checks every byte, guides you through erasing the drive in Disk Utility, and copies everything back. It never erases a drive itself.
- "What jumped to the front?" names the app that came forward by itself, for example while you were typing. No permission needed. Wholdit learns only when you last clicked or pressed a key, never what.
- "Check the Trash" names the app that keeps the Trash from emptying, even an app that you trashed while it was running. No permission needed. It says "Bin" where Finder does.
- Right-click any file, folder or drive in Finder and choose "Check with Wholdit".
- "Who made that sound?" names the app behind a beep, a notification or anything else that used the speakers in the last 10 minutes. It never uses the microphone.
- In Brave, Chrome, Edge and Chromium it also names the tab that is playing, in full screen and on other desktops too. Pause it, mute it, show it, close it, or quit the whole browser. Needs the Accessibility permission, which Wholdit asks for only when you use this.
- Drag any edge or corner to resize the window. Wholdit remembers the size, and Settings has a Reset button.
- A new Plunk, with arms, shiny eyes and a magnifying glass. The app icon changed too.
- Click eject anywhere, for example in Finder. If it fails, Wholdit opens and names what is holding the drive.
- See what keeps your Mac awake, for how long, and quit it.
- A calmer start screen. Ports are folded into one line until you open them.
- A tour for new people: a stack of cards that are stuck together. Pull Plunk's handle to take the first one off, and pull an app off a drive by hand. Every step has a button too. See it again with Settings, **Show the Tour**.
- A website, in `site/`.
- The last card of the tour offers a practice file, and to open Wholdit when you log in.
- When macOS's own security check holds a drive, Wholdit says so in plain words.
- When a drive shares its disk with others, the card says which ones eject too.

**Improved**
- Wholdit steps behind when it brings another app forward, so it no longer covers a "Do you want to save?" question. It comes back with the result.
- The buttons at the top match, and lists, settings and text line up on every card.
- If the Accessibility switch belongs to an older build, Wholdit explains how to renew it.
- "Stop waiting" when an eject takes long.
- Command-W closes the window, and Command-Q works on every card.
- Clearer edges in dark mode, and a warning sign on "Force quit".
- Podman and Rancher Desktop are explained like Docker and never quit.

**Fixed**
- The window shrank for a moment after every "Check Again".
- A hidden disk was called "part of this Mac".
- A failing drive could make Wholdit wait forever.
- Some helpers of an app had no "Quit" button.
- An old result could come back when the window was opened again.
- The window opened at every login when the menu bar icon was hidden.
- A file dragged over the icon and dropped elsewhere left the window open.
- Safari, and apps with web pages in them, are now named instead of "com.apple.WebKit.GPU".
- An app that had just been opened could be listed as keeping the Mac awake.
- After Wholdit freed a drive, macOS's own message could stay on "Trying to eject" forever. Now it changes to "was ejected", and OK closes it.
- A disk image that won't delete because it's open as a disk: Wholdit now names the disk and ejects it. It used to say "wait a moment", which never helped.
- A Terminal that is writing to a file no longer gets advice that only fits a Terminal inside a folder.
- Wholdit could say that a drive "was disconnected" when Finder had ejected it properly a moment earlier.
- Release builds now run on Intel Macs too.

## 0.4.0 (not released)

- Drives that won't eject, files that won't delete, and ports already in use
- Plunk, the practice file, settings, and light and dark mode

**Known limits**
- Without admin access, macOS hides what other users and some system processes have open. Wholdit says so when that happens.
- Wholdit has to be running to notice an eject that you started in Finder.
