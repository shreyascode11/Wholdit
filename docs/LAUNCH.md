# Launch

Launch on the day people can install it. A "coming soon" post spends the attention before there is anything to try.

## The video: 15 to 20 seconds, no voice needed

| Time | On screen | Text |
|---|---|---|
| 0–3 s | A drive is dragged to eject. The macOS "in use" message appears | "By WHAT?" |
| 3–6 s | The drive is dropped on Plunk | "Drop it on Unstick" |
| 6–9 s | Card: "VLC is holding SANDISK 64" | (none; the card says it) |
| 9–12 s | Click. Pop! "Safe to unplug" | "One click" |
| 12–16 s | Fast cuts: port 3000 freed, locked file unlocked | "Files. Ports. Drives." |
| 16–19 s | Plunk and the name | "Unstick. Free and open source" |

- Record the real app. Trim waiting time, but never fake a result.
- Make a square or 4:5 version so it fills a phone screen.
- The first three seconds must make sense without sound.
- Use a clean account with no private file names, and hide notifications.
- Turn the same clip into the README GIF.

## LinkedIn posts

Fill in the brackets with true details. Cut anything that didn't happen.

### Post 1: launch day

> My Mac kept telling me a drive was "in use".
>
> It never told me by what.
>
> So I built Unstick. Drop in the thing that's stuck, and it tells you what's holding it, then helps you let it go.
>
> It works for drives that won't eject, files that won't delete, and ports that are already in use.
>
> It's free, open source and makes no network calls.
>
> What's the most annoying "in use" error you've had? I'd like to break Unstick with it.
>
> Link in the comments.

### Post 2: about a week later, the engineering story

Pick one real problem. Good candidates:

- **A process ID can change owner.** Between finding the blocker and clicking the button, the same number can belong to a different app. How Unstick checks before it acts.
- **"Nothing found" and "I couldn't look" are different answers.** Why the app is built to admit it.
- **Why it isn't on the Mac App Store.** What the sandbox prevents.

Structure: the bug → why the obvious fix fails → what you did → what you'd do differently.

### Post 3: the numbers

> Unstick, [N] weeks in: [N] downloads, [N] stars, [N] issues.
>
> The bug I didn't expect: [one real story].
>
> What people asked for most: [real request]. It's in version 1.1.

Small, real numbers with a good lesson are better than big vague ones.

## Other places

Spread these over a few days so you can answer people:

- **Hacker News**, "Show HN: Unstick – see what's stopping your Mac drive from ejecting". Be ready for "why not just use lsof?" A fair answer: "You can. This is for people who don't want to."
- **Reddit**: r/macapps, and r/opensource. Read each one's self-promotion rules first.
- **Product Hunt**
- **SRM Insider**: ask for five testers before launch, not after.

Credit Sloth and lsof openly. People in this community know them and will respect it.

## CV line

Write it after launch, with real numbers:

> Built Unstick, an open-source macOS utility (Swift, SwiftUI) that identifies what is blocking drives, files and ports. [N] downloads, [N] GitHub stars.
