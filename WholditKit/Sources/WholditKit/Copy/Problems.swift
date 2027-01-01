/// What can be asked for when it isn't on the first screen by itself. In the words of the person who has the problem.
public enum Problem: CaseIterable, Sendable {
    case internet, memory, heat, shortcuts, camera, trash, hidden, port

    public var name: String {
        switch self {
        case .internet: "My internet is slow"
        case .memory: "My Mac is slow"
        case .heat: "My Mac is hot or loud"
        case .shortcuts: "My shortcuts don't work"
        case .camera: "Is my camera on?"
        case .trash: "The \(Trash.name) won't empty"
        case .hidden: "It's running, but where?"
        case .port: "A port is taken"
        }
    }
    public var detail: String {
        switch self {
        case .internet: "See which app uses the most"
        case .memory: "See whether its memory is full"
        case .heat: "See what keeps it busy"
        case .shortcuts: "See whether something blocks them"
        case .camera: "The microphone and your screen, too"
        case .trash: "See what is still in use or locked"
        case .hidden: "Find apps without a window"
        case .port: "For developers"
        }
    }
    /// From SF Symbols, all in macOS 12.
    public var symbol: String {
        switch self {
        case .internet: "wifi"
        case .memory: "memorychip"
        case .heat: "thermometer"
        case .shortcuts: "command"
        case .camera: "video.fill"
        case .trash: "trash.fill"
        case .hidden: "eye.slash.fill"
        case .port: "network"
        }
    }
}

extension Labels {
    public static let somethingElse = "Something else?"
    public static let somethingElseDetail = "Internet, a slow Mac, shortcuts and more"
    public static let problems = "What's the problem?"
    public static let problemsLine = "Pick one, and I'll take a look."
}
