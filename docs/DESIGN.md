# Design

## Idea

Wholdit is a calm helper with a bit of mischief. The user arrives annoyed, so the answer comes first and the charm second.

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
| Inspecting | Looks left and right through a magnifying glass |
| Found the blocker | Points at the answer below |
| Fixing | Two pulls at its own handle |
| Fixed | One "pop", a small hop, both hands up, a laugh |
| Couldn't fix | Tilts, hands together, looks sorry. Never cries |

The **pop** is the signature moment. It belongs in every demo, so give it the most care.

## Colour

| Role | Light | Dark |
|---|---|---|
| Panel | System material | System material |
| Accent and buttons | `#0F766E` teal | `#2DD4BF` |
| Text on accent | `#FFFFFF` | `#06302C` |
| Plunk's cup | `#E11D48` raspberry | `#FB7185` |
| Plunk's handle | `#D6A15E` wood | `#E0B27A` |
| Plunk's shading | cup `#FB5C7E` to `#BE123C`, handle `#B07F42`, cheeks `#FF8FA6` | cup `#FDA4B4` to `#E8536C`, handle `#BD8F58`, cheeks `#FFC2CC` |
| Warning | System orange | System orange |

Raspberry belongs to Plunk. Don't use it for errors, or Plunk will look like an alarm.

## Type and spacing

- SF Pro Rounded for the headline, SF Pro for the rest, SF Mono for ports and paths
- Headline 17 pt semibold, body 13 pt, details 11 pt
- Panel 340 pt wide unless the user changes it, 16 pt padding, 16 pt corners. Plunk is 84 pt tall
- One main button per card
- News about the last step ("something restarted it") goes under the headline, with a warning sign

## Window size

- Every edge and corner can be dragged. The width goes from 320 to 640 pt and is remembered.
- Until someone drags the height, the window is exactly as tall as what it shows.
- The start screen and cards with a long list each remember their own height. Short cards can be dragged taller, but the next card fits its content again.
- The start screen may be lower than its content. Then it scrolls under Plunk, who stays in place. In a window with its own height, lists are shown whole.
- Other cards never get lower than their content, so no button is hidden. Only a very small display makes them scroll.
- In a taller window the long list grows first. Then Plunk grows into the free space, up to 1.8 times.
- **Reset** in Settings goes back to the normal size. So does a double-click on the top edge.

## Screens

### Start screen

```text
┌──────────────────────────────────┐
│            (Plunk)               │
│       What's stuck?              │
│ ┌ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ┐ │
│  Drop a drive, file or folder here │
│           [ Choose… ]            │
│ └ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ┘ │
│  Drives                          │
│ ┌──────────────────────────────┐ │
│ │ SANDISK 64          [Eject]  │ │
│ └──────────────────────────────┘ │
│  Keeping your Mac awake          │
│ ┌──────────────────────────────┐ │
│ │ Music               [Quit…]  │ │
│ │ For 8 minutes, using sound   │ │
│ └──────────────────────────────┘ │
│  Who made that sound?            │
│ ┌──────────────────────────────┐ │
│ │ Mail             [Settings…] │ │
│ │ Notification, 2 minutes ago  │ │
│ └──────────────────────────────┘ │
│ ┌──────────────────────────────┐ │
│ │ Ports                      › │ │
│ │ For developers. 4 in use     │ │
│ └──────────────────────────────┘ │
└──────────────────────────────────┘
```

**What jumped to the front?** comes after the drives, but only when something did. An empty section would suggest that Wholdit sees everything.

Rows sit in groups with 10 pt corners. Ports are folded, because most people never need them, and stay open once someone opens them.

**Quit…**, **Stop…** (for small tools) and **Free…** open a card and close nothing. Things that Wholdit can't quit say **Details** instead.

### Blocked

```text
┌──────────────────────────────────┐
│  VLC is holding SANDISK 64       │
│                                  │
│  [icon] VLC                      │
│         has lecture.mp4 open     │
│                                  │
│  [ Quit VLC and eject ]          │
│  Show VLC              Details ▸ │
└──────────────────────────────────┘
```

### Done

```text
┌──────────────────────────────────┐
│            (Plunk, pop!)         │
│        Safe to unplug            │
│        SANDISK 64 is out.        │
└──────────────────────────────────┘
```

### A browser tab that plays

```text
┌──────────────────────────────────┐
│  [icon] “lofi radio” is playing  │
│         A tab in Brave Browser   │
│                                  │
│  [ Pause ]                       │
│  Close tab   Show tab            │
│  Back   Quit Brave Browser       │
└──────────────────────────────────┘
```

With several tabs, each has its own row with **Mute** (or **Show**) and **Close**. The big button is always the gentlest thing that works: Pause, then Mute, then Close.

Also design: inspecting, waiting for an app to save, several blockers, nothing found, unknown blocker, and something restarted it.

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
- Buttons say exactly what happens: "Quit VLC and eject", never "Fix" or "OK".

## Motion and sound

- Panel opens in 0.2 s. The pop is a spring of about 0.4 s.
- The answer never waits for an animation.
- With Reduce Motion on, use fades and no hop.
- One soft pop sound, **off** by default.

## Accessibility

- Everything works with the keyboard. Escape and Command-W close the panel.
- VoiceOver reads the headline first, then the button. Plunk is decorative and hidden from it.
- Text contrast is at least 4.5:1. Check both colour modes.
- Never use colour alone to show state.
- Every drop has a click alternative ("Choose…").
