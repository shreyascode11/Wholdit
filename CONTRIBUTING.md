# Contributing

Thanks for helping. Bug reports from real Macs are the most useful thing you can give: every "it named the wrong app" makes Wholdit better.

## Report a bug

Use the bug form under **Issues**. If you attach a screenshot, check it for private file names first. For anything that could close the wrong program, read [SECURITY.md](SECURITY.md) instead.

## Build it

You need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
scripts/test.sh        # the tests, in a few seconds
scripts/build-app.sh   # builds the app and prints where it is
```

`project.yml` describes the Xcode project. Change that file, not the generated `.xcodeproj`.

## Where things are

| Folder | What |
|---|---|
| `WholditKit/Sources/WholditKit` | All the logic. No windows or views |
| `WholditKit/Sources/WholditKit/Copy` | Every word people read |
| `Wholdit` | The app: menu bar icon, window and Plunk |
| `docs` | How detection works, the safety rules and the design |

## Rules for changes

1. **Never guess.** If Wholdit can't tell what is blocking something, it says so.
2. **Never delete a user's file.**
3. **Never force first.** Ask, wait, then offer force as a separate choice.
4. **Check who a process is right before signalling it.** Numbers get reused.
5. **No analytics, no third-party code in the app, and no network calls** other than the one in `UpdateCheck.swift`, which asks for the newest version number.
6. New logic comes with a test. Tests only touch processes, files and disk images that they made themselves.
7. Sample output in tests comes from a real Mac, with names and private paths removed.

Planning something bigger? Open an issue first, so we can agree that it fits before you put time into it.
