# Wholdit

**Your Mac says it's "in use". Wholdit tells you by what.**

> 🚧 In development. There is nothing to download yet. The list below is the plan for version 1.

<!-- Before release: replace the note above with a GIF of the real app, and remove any feature that doesn't work. -->

Drop in the thing that's stuck. Wholdit names what's holding it and helps you let it go.

## What it does

- **Drives that won't eject.** "VLC has `lecture.mp4` open." Quit it and eject in one click.
- **Files that won't delete.** Find out if the file is open, locked or protected. Each one has a different fix.
- **Ports already in use.** "Port 3000 is held by Node, from `my-app`." Free it without a Terminal command.

## Careful by design

- Asks apps to quit normally, so you can save your work
- Force quits only after a normal quit fails and you confirm
- Never deletes your files
- Never closes critical macOS processes
- Makes no network calls and has no analytics
- Tells you when it can't find the answer

## Install

Coming with the first release. Requires macOS 14 or later.

## Build it yourself

You need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
git clone https://github.com/shreyascode11/Wholdit.git
cd Wholdit
xcodegen generate
open Wholdit.xcodeproj
```

Run the tests with:

```bash
swift test --package-path WholditKit
```

## Limits

- Without admin access, macOS hides some processes. Wholdit says so when that happens.
- It isn't on the Mac App Store, because the App Store sandbox prevents inspecting and quitting other apps.

## Thanks

Wholdit uses `lsof`, which ships with macOS. If you want to see every open file on your Mac, try [Sloth](https://github.com/sveinbjornt/Sloth).

## License

MIT
