# Design

## Idea

Wholdit is a calm helper with a bit of mischief. The user arrives annoyed, so the answer comes first and the charm second.

It must not look like Jelly, a friend's app. That means **no radial wheel, no blob character, no orange**.

## The character: Plunk

Plunk is a small plunger with a face. A plunger's only job is getting things unstuck, so people get the joke before they read the name.

- Wooden handle, rubber cup, two dot eyes and a small mouth on the cup
- The outline must be readable at 18 pt in the menu bar as a single-colour template image
- Draw it in code as SwiftUI shapes, so it can squash and stretch

| State | Plunk does |
|---|---|
| Idle | Stands still. No constant movement |
| Something dragged over | Leans toward it, eyes wide |
| Inspecting | Presses down gently and looks left and right |
| Found the blocker | Points its handle at the card |
| Fixing | Two pulls |
| Fixed | One "pop", a small hop, a smile |
| Couldn't fix | Tilts, looks sorry. Never cries |

The **pop** is the signature moment. It belongs in every demo, so give it the most care.

## Colour

| Role | Light | Dark |
|---|---|---|
| Panel | System material | System material |
| Accent and buttons | `#0F766E` teal | `#2DD4BF` |
| Text on accent | `#FFFFFF` | `#06302C` |
| Plunk's cup | `#E11D48` raspberry | `#FB7185` |
| Plunk's handle | `#D6A15E` wood | `#E0B27A` |
| Warning | System orange | System orange |

Raspberry belongs to Plunk. Don't use it for errors, or Plunk will look like an alarm.

## Type and spacing

- SF Pro Rounded for the headline, SF Pro for the rest, SF Mono for ports and paths
- Headline 17 pt semibold, body 13 pt, details 11 pt
- Panel 340 pt wide, 16 pt padding, 16 pt corners
- One main button per card
- News about the last step ("something restarted it") goes under the headline, with a warning sign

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
│ ┌──────────────────────────────┐ │
│ │ Ports                      › │ │
│ │ For developers. 4 in use     │ │
│ └──────────────────────────────┘ │
└──────────────────────────────────┘
```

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

- Everything works with the keyboard. Escape closes the panel.
- VoiceOver reads the headline first, then the button. Plunk is decorative and hidden from it.
- Text contrast is at least 4.5:1. Check both colour modes.
- Never use colour alone to show state.
- Every drop has a click alternative ("Choose…").
