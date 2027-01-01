# Architecture

## Shape

```text
Drop or pick → Target → Inspector → Diagnosis → Card → Remedy → Verify → Result
                          (WholditKit)          (app)   (WholditKit)
```

All decisions live in `WholditKit`, so they can be tested without a window. The app target draws the results and passes on clicks, so a mistake in a view can't get around a safety rule.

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

## Folders

```text
wholdit/
├── project.yml                     XcodeGen
├── WholditKit/
│   ├── Package.swift
│   ├── Sources/WholditKit/
│   │   ├── Model/                  Target, Blocker, Reason, Remedy, Diagnosis
│   │   ├── Scan/                   LsofScanner, LsofParser, CommandRunner, TreeWalk
│   │   ├── Inspect/                VolumeInspector, FileInspector, PortInspector, SleepInspector, SoundInspector, HiddenInspector, SensorInspector, ShortcutInspector, NetInspector, HeatInspector, MemoryInspector, Top, BrowserTabs, and the watchers for ejects, sound and the front app
│   │   ├── Process/                ProcessIdentity, ProcessResolver, ProcessGuard
│   │   ├── Flow/                   DriveModel, PortModel, FileModel, FormatModel and others: the states of each screen
│   │   ├── Act/                    ProcessActions, VolumeActions, WholeDisk, FileActions, DriveCopier
│   │   ├── Update/                 UpdateCheck (the only code that goes online), UpdateModel, AppVersion
│   │   └── Copy/                   All user-facing sentences
│   └── Tests/WholditKitTests/
│       └── Fixtures/
├── Wholdit/
│   ├── WholditApp.swift
│   ├── StatusItem/                 NSStatusItem, drop target
│   ├── Panel/                      Floating panel and SwiftUI cards
│   ├── Tour/                       The first minute: its window, and the stack of cards
│   ├── Scene/                      The picture on top of every card
│   ├── Character/                  Plunk, its poses, and the drawing of the app icon
│   ├── Preferences.swift           Open at login, sound, tour seen
│   └── Resources/                  AppIcon.icns, made by scripts/make-icon.sh
├── site/                           The website: one page, no build step, loads nothing from elsewhere
└── docs/
```

## Core types

A sketch. Improve it if the code asks for it, but keep the separation.

```swift
public enum Target: Sendable, Hashable {
    case volume(URL)
    case item(URL)
    case port(UInt16)
}

public struct ProcessIdentity: Sendable, Hashable {
    public let pid: pid_t
    public let startSeconds: UInt64
    public let startMicroseconds: UInt64
    public let executablePath: String
    public let userID: uid_t
}

public struct Blocker: Sendable, Identifiable {
    public let id: UUID
    public let displayName: String        // "VLC"
    public let kind: Kind                 // app, shell, devTool, system, unknown
    public let processes: [ProcessIdentity]
    public let evidence: [Evidence]       // open file, cwd, listening port, refused eject
}

public enum Reason: Sendable {
    case heldBy(Blocker)
    case locked(itself: ItemKind?, inside: Int)
    case folderLocked(String)
    case noPermission(folder: String)     // and a few more, see Model.swift
    case notAllowed                       // macOS says no, reason unknown
    case readOnlyVolume
    case protectedBySystem
    case missing
}

public enum Remedy: Sendable {
    case reveal(ProcessIdentity)
    case quit(Blocker)
    case unlock([FileID])                 // path, device and inode
    case explainOnly
}

public struct Diagnosis: Sendable {
    public let target: Target
    public let findings: [Finding]        // Reason plus Remedy, most likely first
    public let completeness: Completeness // complete, partial(why), blockedButUnknown
}
```

`completeness` matters. "I checked everything and found nothing" and "I couldn't check everything" must never look the same on screen.

`Mood` (in `Flow/`) is worked out from the state on screen, so Plunk can only pop after a fix that was checked. The view decides how a mood looks, never which one it is.

Force quit is deliberately **not** a `Remedy`. It exists only as a follow-up that `ProcessActions` allows after a polite attempt.

## Protocols for testing

```swift
public protocol CommandRunning: Sendable {
    func run(_ executable: URL, _ arguments: [String], timeout: Duration) async throws -> CommandOutput
}
public protocol OpenFileScanning: Sendable { /* file, folder, volume, port */ }
public protocol ProcessInspecting: Sendable { /* identity, parent, cwd, name */ }
public protocol VolumeUnmounting: Sendable { /* siblings, eject */ }
public struct SleepInspector { /* who keeps the Mac awake */ }
public struct SensorInspector { /* who uses the camera, the microphone and the screen */ }
public final class EjectWatcher { /* hears about ejects started by other programs */ }
```

Tests use fakes for these. Integration tests use the real versions against things they create.

## App states

```text
idle → inspecting → diagnosed → fixing → verifying → fixed
                        ↑          ↓          ↓
                        └── waitingForApp ← stillStuck
any state → failed(message) → idle
```

Use `@MainActor` models that are `ObservableObject`s, with an enum for state: one each for drives, ports and files. Only one is active at a time, and a drop resets the others. Avoid several booleans that can contradict each other.

- A new drop cancels the running inspection.
- Every result carries the ID of its inspection. Ignore late results from an old one.

## Status item and panel

- Use `NSStatusItem`, because SwiftUI's `MenuBarExtra` gives no reliable control over drops on its icon.
- For the drop target, try a transparent `NSView` subview on the button that registers for `.fileURL` and passes clicks through. Setting the button window's delegate has been reported not to work.
- Use one non-activating `NSPanel`, so the user's app keeps focus. It opens under the icon, or near the top right when the icon is hidden. It has a close button and stays open until closed, because dragging something onto it starts with a click elsewhere.
- The panel floats, but steps behind when its own buttons bring another app forward, such as "Show Word". It comes back with the result, or with a click on the icon. macOS counts clicks up to half a second late, so it waits before deciding.
- `PanelController.fit()` sets the size of the window. The content only reports how tall it wants to be, and `Preferences` keeps the size that the user dragged.
- `LSUIElement = YES`: no Dock icon.
- The menu bar icon can be hidden behind the notch or crowded out. Opening the app again from Finder must show the panel as a normal window that also accepts drops.

## Permissions

| Permission | Used for | Plan |
|---|---|---|
| Accessibility | Optional. Naming and stopping a single browser tab, and the play/pause key | Ask only when the user opens the card of a playing browser and presses **Give Permission…**. Never at launch |
| Full Disk Access | Not used in v1 | Don't ask |
| Automation | Not used in v1 | Don't ask |
| Removable volumes | macOS may ask when reading a drive | Add `NSRemovableVolumesUsageDescription` with a clear reason |

Asking for almost nothing is a feature. Say so in the README.

## Decisions

| Decision | Why |
|---|---|
| No sandbox | It prevents inspecting and quitting other apps |
| lsof, not libproc | Apple marks the path-search header as private and subject to change. The one exception is `proc_pidpath`, because the safety check needs a process's path and nothing else gives it for every process |
| `WholditKit` imports one AppKit class, `NSRunningApplication` | It is the only polite way to ask an app to quit. No UI types |
| `AppControlling` is internal | The app target can end a process only through `ProcessActions`, which checks first |
| No admin helper in v1 | Large security risk for a small gain |
| XcodeGen | A readable project file, and no merge conflicts in a generated one |
| macOS 12 minimum | The oldest that Apple's current tools can build for. What macOS 13 and 14 added has a stand-in in one of the two files named `OlderMacs.swift`. A debug build with `--snapshots <folder> --as-macos-12` draws every screen the way macOS 12 gets it |
