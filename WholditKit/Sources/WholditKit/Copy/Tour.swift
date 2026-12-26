/// The first minute with Wholdit, one thing at a time.
public enum TourStep: Int, CaseIterable, Sendable {
    case hello, pull, ways, more, ready

    public var next: TourStep? { TourStep(rawValue: rawValue + 1) }
    public var before: TourStep? { TourStep(rawValue: rawValue - 1) }

    public var title: String {
        switch self {
        case .hello: "Hi, I'm Plunk"
        case .pull: "Preview is holding your drive"
        case .ways: "Three ways to ask me"
        case .more: "I notice other things, too"
        case .ready: "You'll find me up here"
        }
    }
    public var text: String {
        switch self {
        case .hello: "Your Mac says something is “in use”, but not by what. I do. Pull my handle, and I'll show you."
        case .pull: "Here's an example. macOS only says “in use”. I name the app. Grab me and pull it off!"
        case .ways: "Use whichever is closest."
        case .more: "Pick one to see what I do about it."
        case .ready: "Click me in the menu bar when something is stuck. Can't see me? Just open Wholdit again."
        }
    }
    public var button: String {
        switch self {
        case .hello: "Show Me"
        case .pull: "Pull It Off"
        case .ways, .more: "Next"
        case .ready: Labels.tryPractice
        }
    }
}

public enum TourWay: CaseIterable, Sendable {
    case drop, finder, nothing

    public var title: String {
        switch self {
        case .drop: "Drop it on me"
        case .finder: "Right-click it in Finder"
        case .nothing: "Or eject like you always do"
        }
    }
    public var text: String {
        switch self {
        case .drop: "A drive, a file or a whole folder."
        case .finder: "Then choose \(Labels.service)."
        case .nothing: "If macOS refuses, I open by myself with the answer."
        }
    }
}

public enum TourTopic: CaseIterable, Sendable {
    case sleep, sound, file, windows, port

    public var name: String {
        switch self {
        case .sleep: "Sleep"
        case .sound: "Sounds"
        case .file: "Files"
        case .windows: "Windows"
        case .port: "Ports"
        }
    }
    public var text: String {
        switch self {
        case .sleep: "Your Mac won't sleep? I show which apps keep it awake, and for how long."
        case .sound: "Something made a sound? I name the app, and in Brave and Chrome even the tab."
        case .file: "A file won't delete? It may be open, locked or protected. I find the real reason."
        case .windows: "A drive won't work on Windows? I help you change that without losing your files."
        case .port: "For developers: a port is taken? I name the project that uses it, and free it."
        }
    }
}

extension Labels {
    public static let tourPulledTitle = "Safe to unplug"
    public static let tourPulledText = "That was only an example. With a real app I ask it to quit, so you can still save your work."
    /// On the last card, when the icon can't be seen.
    public static let tourHiddenTitle = "Open me when you're stuck"
    public static let tourHiddenText = "My icon doesn't show in your menu bar right now. Just open Wholdit again, and I'm here."
    public static let tourNext = "Next"
    public static let showTour = "Show the Tour"
    public static func tourProgress(_ step: TourStep) -> String { "Step \(step.rawValue + 1) of \(TourStep.allCases.count)" }
}
