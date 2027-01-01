# Design

## Idea

Wholdit is a calm helper with a bit of mischief. The user arrives annoyed, so the answer comes first and the charm second.

**Every card opens with a small scene:** the stuck thing, the icon of what is holding it stuck to its corner, and Plunk beside it. Plunk points at the icon, pulls on it like a real plunger, and pops it off. The picture says the same as the headline below it.

It must not look like Jelly, a friend's app. That means **no radial wheel, no blob character, no orange**.

## The character: Plunk

Plunk is a small plunger with a face. A plunger's only job is getting things unstuck, so people get the joke before they read the name.

- Wooden handle, shaded rubber cup, two shiny eyes, soft cheeks, a small mouth and two short arms
- The arms act: they wave, reach, hold a magnifying glass, point and cheer
- The outline must be readable at 18 pt in the menu bar as a single-colour template image
- Draw it in code as SwiftUI shapes, so it can squash and stretch

| State | Plunk does |
|---|---|
| Window opens | One short wave and a blink |
| Idle | Stands still. No constant movement. The eyes follow the pointer while it is over the window |
| Something dragged over | Reaches for it with both hands, eyes wide |
| Inspecting | Stands to the right and holds a magnifying glass over the stuck thing |
| Found the blocker | Points sideways at the holder's icon |
| Fixing | Sticks to the icon and tugs, both hands on the handle, eyes squeezed |
| Fixed | One "pop", a small hop, both hands up, a laugh. The icon flies off and a tick springs in |
| Couldn't fix, or no answer | Tilts, hands together, looks sorry. Never cries |

The **pop** is the signature moment. It belongs in every demo, so give it the most care.

## Colour

| Role | Light | Dark |
|---|---|---|
| Panel | Glass with frost | Glass with frost |
| Accent and buttons | `#0F766E` teal | `#2DD4BF` |
| Text on accent | `#FFFFFF` | `#06302C` |
| Plunk's cup | `#E11D48` raspberry | `#FB7185` |
| Plunk's handle | `#D6A15E` wood | `#E0B27A` |
| Plunk's shading | cup `#FB5C7E` to `#BE123C`, handle `#B07F42`, cheeks `#FF8FA6` | cup `#FDA4B4` to `#E8536C`, handle `#BD8F58`, cheeks `#FFC2CC` |
| Supporting text | `#54585D` | `#B9BDC3` |
| Warning | System orange | System orange |

With **Increase Contrast** on: accent `#0B5A54` / `#5EEAD4`, supporting text `#2E3236` / `#E4E7EB`, and stronger lines around groups.

Raspberry belongs to Plunk. Don't use it for errors, or Plunk will look like an alarm.

## Type and spacing

- SF Pro Rounded for the headline, SF Pro for the rest, SF Mono for ports and paths
- Headline 17 pt bold, body and supporting line 13 pt, details 11 pt
- Panel 340 pt wide unless the user changes it, 16 pt padding. Window corners 24 pt, groups 14 pt
- The window is glass, see below

## The glassy skin

The owner asked for a glossy look like on an iPhone (26 December 2026). People like that look, but their main complaints about it are text that is hard to read, and lag. So:

- **The window** is real Liquid Glass on macOS 26 and later, and the material of menus before that. Between the glass and the text lies a frost (`#FAFBFC` at 70%, `#1B1D21` at 66%), so that nothing behind the window disturbs the text. Measured over black, white and red: supporting text at least 5.0:1.
- **Buttons, groups, tiles and Plunk** have a drawn gloss: light from above, a bright rim, a soft shadow. No system glass on top of the glass: that is hard to read and slow.
- **Symbols** stand on small coloured tiles, like in Settings on an iPhone. Teal for ports, amber for sounds, dark for command-line tools, grey for macOS and locks. Real app icons stay as they are.
- Words that can be clicked are `#0B5A54` in light mode.
- Reduce Transparency makes the window solid. Increase Contrast turns the gloss down and the frost up.

## The card

One layout for drives, files, ports, sleep, sound and the front app, and for looking, waiting, done and failed. Everything is centred.

| Part | Rules |
|---|---|
| Top bar, 32 pt | Close, then **Back** on cards that can go back. The menu on the right. All three are the same round 22 pt button, 9 pt from the edge. The red button of macOS is hidden, because it is smaller and coloured |
| Scene, 308 x 124 pt | See below. Hidden from VoiceOver |
| Headline | Names the holder: "Node is using port 3000" |
| Supporting line | One new fact. Never repeats the headline |
| Buttons | At most two capsules, 34 pt high. The quieter one on the left, the main one wider on the right. Stacked when a long name doesn't fit |
| Menu | Everything else: Details, Check Again, Close Tab, Quit Browser. Then Settings and Quit Wholdit |

- News about the last step ("something restarted it") goes under the headline, with a warning sign.
- With several holders or tabs, the list with its own buttons stands under the headline.
- Every list lies on a group, with 28 pt icons, 12 pt at the sides and a line between the rows. That goes for Settings too. Words outside a group that belong to it start where the text in the group starts.
- Centred text has lines of about the same length (`Balanced`), never a single word on the last one. A warning sign stands right beside its text.
- Title Case on buttons and menus, sentence case everywhere else.

## The scene

Positions inside 308 x 124 pt. Icons are placed by their top left corner, Plunk by the middle of its foot.

| Piece | Where | What |
|---|---|---|
| Stuck thing | 88 x 88 at (58, 22) | The real Finder icon for drives and files. A simple drawing of a Mac, a speaker or a port. For the camera, microphone and screen, the Mac has a light in the colour of macOS's own dot: green, orange or purple. For shortcuts it's a ⌘ key, pressed down while it's stuck, and for the internet a small router with the Wi-Fi symbol. When something works the Mac hard, or macOS says that it's hot, three small lines of warm air stand above it. They don't move |
| Holder | 46 x 46 at (122, 68) | The real app icon, a lock, or a terminal tile for command-line tools. **Nothing at all when it's unknown** |
| Tick | 34 pt at (126, 76) | Accent colour, only after a fix that was checked |

| Moment | Plunk, 79 pt tall |
|---|---|
| Start | Foot at (154, 112), alone, idle |
| Looking | Foot at (214, 112), mirrored, magnifying glass towards the stuck thing |
| Found | Foot at (214, 112), mirrored, pointing sideways at the holder |
| Pulling | Foot at (161, 77) on the holder, turned 46 degrees around the foot, tugging |
| Done | Foot back at (214, 112), the pop. The holder flies up and right and fades |
| No answer, or failed | Foot at (214, 112), sorry |

With several holders, the first one's icon is shown with "+2" on it.

When something is stuck, the whole picture is moved 6 pt to the left, and while Plunk pulls 6 pt to the right. That puts what is drawn in the middle, give or take 7 pt.

## Window size

- Every edge and corner can be dragged. The width goes from 320 to 640 pt and is remembered.
- Until someone drags the height, the window is exactly as tall as what it shows.
- The start screen and cards with a long list each remember their own height. Short cards can be dragged taller, but the next card fits its content again.
- While it only looks ("Checking…"), the window never gets lower. It gets its new height with the answer. **Check Again** that leads to the same answer changes nothing, also when the user dragged the window taller.
- The start screen may be lower than its content. Then it scrolls under the scene, which stays in place. In a window with its own height, lists are shown whole.
- Other cards never get lower than their content, so no button is hidden. Only a very small display makes them scroll.
- In a taller window the long list grows first. Then the scene grows into the free space, up to 1.8 times.
- **Reset** in Settings goes back to the normal size. So does a double-click on the top edge.

## Screens

### The tour

New people see it once. Settings, **Show the Tour** opens it again.

It is a stack of cards that are stuck to each other, and the plunger takes them off. That is the whole idea of Wholdit, felt before it is read. So there are no page dots: the cards that are still to come can be seen below the top one.

| Card | Colour | What happens |
|---|---|---|
| Hi, I'm Plunk | Teal | Pull the handle, which sticks out of the card, and the card comes off |
| Preview is holding your drive | Night | Pull Preview off the drive. Then it says that this was an example |
| Three ways to ask me | Mint | Drop, right-click in Finder, or just eject |
| I notice other things, too | Paper | Sleep, sounds, files, Windows, ports |
| You'll find me up here | Teal | Open at login, and a practice file |

- **A pull is never the only way.** Every card has a button, Return presses it, the left arrow goes back, and Escape leaves.
- Plunk stretches as far as he is pulled, and snaps back when he is let go too early. A card comes off after 120 points.
- A card stays solid while it flies off, or its words would mix with those of the next one.
- At the end Plunk flies to his icon in the menu bar. When the icon can't be seen there, he doesn't, and the last card says how to open Wholdit instead.
- With Reduce Motion on, the cards fade and nobody flies.
- The colours are the same in light and in dark mode. They are in `Theme.swift`, like all others.

### Start screen

```text
┌──────────────────────────────────┐
│ (x)                          (…) │
│            (Plunk)               │
│         What's stuck?            │
│ Drop a drive, file or folder,    │
│          or choose…              │
│ ┌──────────────────────────────┐ │
│ │ SANDISK 64          ( Eject )│ │
│ │ Music                      › │ │
│ │ Keeps your Mac awake         │ │
│ │ Mail                       › │ │
│ │ Notification, 2 minutes ago  │ │
│ │ Ports                      › │ │
│ │ 4 in use, for developers     │ │
│ │ Something else?            › │ │
│ │ Internet, a slow Mac…        │ │
│ └──────────────────────────────┘ │
└──────────────────────────────────┘
```

- One group of rows, 48 pt each, with what is happening now: drives, what blocks the shortcuts, what jumped to the front, who uses the camera, the microphone or the screen, what keeps the Mac awake, sounds, apps without a window, ports. Nothing to show means no row.
- **What has closed isn't listed.** When an app closes, its rows go within a second. Only a notification stays for 2 minutes, because its app may not have been open at all.
- Drives have an **Eject** button. All other rows can be clicked anywhere and show a chevron. Clicking a row never closes anything.
- **Something else?** comes after what is happening now, and is always there. It opens a page with the checks that only run when asked, in the words of the person who has the problem: "My internet is slow", not "Internet Use". The most common comes first, ports for developers last. The **…** menu has the same checks. Back from one of them leads to this page again.
- A new version of Wholdit is the last row, with **Get It**. Last, so that it never moves something that is about to be clicked. No badge, no window of its own, and no sound: it isn't what people opened Wholdit for.
- A check that failed has a row that says so. "Couldn't check" must never look like "nothing".
  - One exception: the camera, microphone and screen. On a macOS that doesn't write down who uses them, that row would always be there. The page in the menu says it instead.
- **Ports** opens a page with the full list and "Check another port". The menu goes there too, for when no port is in use.
- **Camera, Microphone, Screen…** is in the menu, for asking when nobody is listed.
- **Shortcuts Not Working…** is in the menu, too. It has a row only when something is really stuck, never while someone types a password. For the check Wholdit comes to the front for up to 10 seconds, says so, and then gives the front back.
- **Internet Use…** is only in the menu and under **Something else?**. It never measures for a row of its own, because measuring takes much of the processor. The card names the one that uses the most, with up to 4 more under it. A click on one of them opens it, with its own buttons.
- **Hot or Loud…** works the same way: it measures for 5 seconds when asked, and lists three at most. No numbers in percent, only "about a third of the processor".
- **Memory…** looks once, in under a second. When the memory is fine it names nobody. **Done** is the main button, and a link, "Is your Mac slow? See what keeps it busy", starts the check of **Hot or Loud…**. Never that name on this card: it makes no sense there. Otherwise all three are in the list, and none is singled out. No gauge, no score, and nothing in the menu bar.
- **Check the Trash**, **Settings** and **Quit Wholdit** are in the menu.
- **Running without a window** is one row, with the names under it, and opens a page with the list. Most of these are normal, so they don't get a row each. Apps that **only look open** have a row of their own, and a button on the page for each dot.
- During a drag the whole window lights up.

A drive's row has two buttons: the drive itself, which shows where it works, and **Eject**. Under its name stands where it works, or what ejects along with it. While a copy runs, a row "Copy of SANDISK 64" leads back to it.

### Changing where a drive works

The same card as everywhere, with numbered steps in the group. The progress bar is ours, because the one from macOS turns grey as soon as another app is in front. Plunk looks through the magnifying glass while copying, and pops only after everything is back and compared.

### Blocked, and done

```text
┌──────────────────────────────────┐  ┌──────────────────────────────────┐
│ (x) (<)                      (…) │  │ (x)                          (…) │
│    [drive][VLC]<-(Plunk)         │  │    [drive][tick]  (Plunk, pop!)  │
│    VLC is holding SANDISK 64     │  │          Safe to unplug          │
│     It has lecture.mp4 open.     │  │        SANDISK 64 is out.        │
│ (Show VLC) (Quit VLC and Eject)  │  │ (             Done             ) │
└──────────────────────────────────┘  └──────────────────────────────────┘
```

### Waiting

First only **Stop Waiting**. After three seconds **Show VLC** is the main button. After ten seconds **Force Quit…** stands on its left, and stopping moves to Back and the menu. Force Quit… asks again: **Keep Waiting** is the main button and what Return does.

Also design: inspecting, several blockers, nothing found, unknown blocker, and something restarted it.

## Wording

Name the thing, say what it is doing, then offer the fix.

| Moment | Text |
|---|---|
| Inspecting | "Looking for what's holding it…" |
| File open | "Preview has `Notes.pdf` open." |
| File locked | "This file is locked." Never add "nothing is using it", because macOS hides what other users have open |
| Shell | "A Terminal window is inside `Projects`. Close it, or type `cd ~` there." |
| Port | "Port 3000 is held by Node, from `jewellery-app`." |
| Waiting | "Word may be asking you to save. Check its window." |
| File is free | "It's free. Try deleting it now." |
| Port is free | "Port 3000 is free." |
| Restarted | "Port 3000 was freed, but something restarted it." |
| Unknown | "Something is using this, but macOS won't show me what. Restarting your Mac should release it." |

- No "process", "PID", "SIGTERM" or "mount" outside Details.
- No "Oops!", and no blaming the user.
- Buttons say exactly what happens: "Quit VLC and Eject", never "Fix" or "OK".

## Motion and sound

- Panel opens in 0.2 s. The pop is a spring of about 0.4 s.
- The height of the window changes over 0.32 s, and the top edge stays where it is. The pieces of the scene move with a spring of about 0.45 s. Text crossfades.
- The answer never waits for an animation.
- With Reduce Motion on, only fades: nothing moves, tugs or hops, and the window changes its height at once.
- One soft pop sound, **off** by default.

## Accessibility

- Everything works with the keyboard. Escape and Command-W close the panel.
- VoiceOver reads the headline first, then the button. Plunk is decorative and hidden from it.
- Text contrast is at least 4.5:1. Check both colour modes.
- Never use colour alone to show state.
- Every drop has a click alternative ("Choose…").

## The website

One page in `site/`, in plain HTML, CSS and JavaScript. Open `site/index.html` through any small web server, for example `python3 -m http.server -d site`.

- **The idea:** the message from macOS is stuck to the page. Pull it off with the plunger, and the answer from Wholdit is under it. The page is a stack of cards in the colours of the tour.
- **One grid:** 1152 px, in two halves or three thirds with 48 px between them. Everything starts and ends on it. In a row of the wall, the pictures end on one line, so the titles start on one.
- **The wall:** "What's stuck?" is seven things, each drawn the way people meet it: a message from macOS, one from Windows, a Terminal, a clock at night. Under each is the real answer. A click pulls it off, or a pull on Plunk, who goes to whatever is pointed at. The message at the top counts too, and even the headline gets its answer.
- **The film** shows the way from the download to the first start, and plays after a click on Download. The step it shows lights up beside it. `node scripts/video/make.mjs <folder>` draws it from `scripts/video/scene.html`; then copy both files to `site/images`. When its times change, change `data-at` in `site/index.html` too.
- **Only real pictures of the app.** Everything else is drawn, and the page says so about the film. They come from `--snapshots`, in light and dark, and are turned into WebP.
- It keeps the promise of the app: no cookies, no tracking, no request to another server. Its Content Security Policy enforces that.
- Headlines are in Baloo 2 (Open Font License, in `site/fonts`), text is in the system font.
- It works with the keyboard, with a screen reader, without JavaScript, and with Reduce Motion.
- It says only what is true today, also about the warning that macOS shows for a download.
- **Download** is one click everywhere: every button is the file itself, and then the page goes to the film and the steps. On anything but a Mac it says that Wholdit needs one.
- **Questions** are in four groups. The page shows only the four topics, and a tap opens one, because 25 questions in a row are a wall. That works before the script has loaded. The search looks for every word that is typed, in the question, its answer and `data-words`, which holds words that people use and the text doesn't.
- **Ratings** go the same way as reports: GitHub opens with "Rating: 4 of 5" as the title. `build-site.py` uses only that number, one for each account, never the maker's own. What people write is behind a link, because it can be changed after anyone has checked it. Spam gets the label `invalid`. Without ratings the page says that there are none.
- **Reports:** the form opens GitHub with everything filled in, and the person sends it there. Plunk looks worried until the form is complete.
- **While something loads, its shape is there.** Pictures show the outline of an answer, the film a slow pulse. A picture that never comes is replaced by its description. Nothing on the page moves when they arrive.
- **Search engines and AI assistants** read the same as people. `build-site.py` makes the data in the head (schema.org), `llms.txt` and `sitemap.xml` from the page itself, never from what strangers wrote. The forms and two read-only tools (`find_answer`, `get_download`) are there for assistants in the browser (WebMCP). Links with `rel="me"` are the maker's own pages. To check: Lighthouse, on the page under `/Wholdit/`.
- **It keeps itself up to date.** `scripts/build-site.py` fills in the version, "What's new" (from `CHANGELOG.md`) and the known problems (from GitHub issues). `.github/workflows/website.yml` runs it after a change to the site, a release, a confirmed report, or a rating. `scripts/build-site.py build/site --sample` shows the page with made-up reports.
- **Titles of reports are written by strangers.** So only issues with the label `confirmed` are shown, their HTML is escaped, and when the writer changes the title later, it has to be confirmed again. `scripts/build-site-test.py` tests this.
- The address is https://shreyascode11.github.io/Wholdit/
