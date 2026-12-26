import SwiftUI
import UniformTypeIdentifiers
import WholditKit

/// The real Finder icons. Kept, because a drive that is out has no icon any more.
@MainActor enum SceneIcons {
    private static var kept: [URL: NSImage] = [:]
    private static var lastDrive: NSImage?

    /// Things can get a new icon, so nothing is kept for longer than the window is open.
    static func forget() { kept = [:] }

    static func drive(_ url: URL?) -> NSImage {
        guard let url else { return lastDrive ?? unknownDrive }
        let icon = volume(url)
        lastDrive = icon
        return icon
    }
    /// For the list, where nothing was ejected yet.
    static func volume(_ url: URL) -> NSImage { icon(url, orElse: unknownDrive) }
    /// For a drive that was gone before its icon was needed. The type "volume" would give a folder.
    private static var unknownDrive: NSImage { NSImage(contentsOfFile: "/System/Library/Extensions/IOStorageFamily.kext/Contents/Resources/External.icns") ?? NSWorkspace.shared.icon(for: .volume) }
    static func item(_ url: URL) -> NSImage { icon(url, orElse: NSWorkspace.shared.icon(for: url.hasDirectoryPath ? .folder : UTType(filenameExtension: url.pathExtension) ?? .data)) }
    static func app(_ path: String) -> NSImage { icon(URL(fileURLWithPath: path), orElse: NSWorkspace.shared.icon(for: .application)) }

    private static func icon(_ url: URL, orElse other: @autoclosure () -> NSImage) -> NSImage {
        if let icon = kept[url] { return icon }
        let icon = FileManager.default.fileExists(atPath: url.path) ? NSWorkspace.shared.icon(forFile: url.path) : other()
        kept[url] = icon
        return icon
    }
}

/// The big thing on the left, drawn on 88 by 88 points.
struct StuckIcon: View {
    let stuck: SceneSpec.Stuck
    static let size: CGFloat = 88

    var body: some View {
        Group {
            switch stuck {
            case .drive(let url): Image(nsImage: SceneIcons.drive(url)).resizable()
            case .item(let url): Image(nsImage: SceneIcons.item(url)).resizable()
            case .trash: Image(nsImage: NSImage(named: NSImage.trashFullName) ?? NSWorkspace.shared.icon(for: .folder)).resizable()
            case .mac: mac
            case .speaker: speaker
            case .port(let number): port(number)
            }
        }
        .frame(width: Self.size, height: Self.size)
    }

    private var body3D: LinearGradient { LinearGradient(colors: [Theme.thingLight, Theme.thing], startPoint: .top, endPoint: .bottom) }

    private var mac: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 6).fill(Theme.thingDark)
                .overlay { RoundedRectangle(cornerRadius: 3).fill(LinearGradient(colors: [Theme.screenLight, Theme.screen], startPoint: .topLeading, endPoint: .bottomTrailing)).padding(4) }
                .frame(width: 68, height: 46)
            UnevenRoundedRectangle(topLeadingRadius: 1, bottomLeadingRadius: 6, bottomTrailingRadius: 6, topTrailingRadius: 1).fill(body3D)
                .overlay(alignment: .top) { UnevenRoundedRectangle(bottomLeadingRadius: 3, bottomTrailingRadius: 3).fill(Theme.thingShade).frame(width: 16, height: 3) }
                .frame(width: 86, height: 8)
        }
        .shadow(color: .black.opacity(0.18), radius: 2, y: 2)
    }

    private var speaker: some View {
        RoundedRectangle(cornerRadius: 12).fill(body3D).overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.thingShade, lineWidth: 1) }
            .overlay {
                VStack(spacing: 6) { cone(18); cone(36) }
            }
            .frame(width: 56, height: 80)
            .shadow(color: .black.opacity(0.18), radius: 2, y: 2)
    }
    private func cone(_ size: CGFloat) -> some View {
        Circle().fill(Theme.thingDark).overlay { Circle().strokeBorder(Theme.thingShade, lineWidth: 2) }
            .overlay { Circle().fill(Theme.thingShade).frame(width: size * 0.36, height: size * 0.36) }
            .frame(width: size, height: size)
    }

    /// A socket in a wall plate, with the number under it.
    private func port(_ number: UInt16?) -> some View {
        RoundedRectangle(cornerRadius: 14).fill(body3D).overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.thingShade, lineWidth: 1) }
            .overlay {
                VStack(spacing: 5) {
                    ZStack(alignment: .top) {
                        Socket().fill(Theme.thingDark)
                        HStack(spacing: 3) { ForEach(0..<6, id: \.self) { _ in RoundedRectangle(cornerRadius: 0.5).fill(Theme.contact).frame(width: 2.5, height: 9) } }.padding(.top, 3)
                    }
                    .frame(width: 46, height: 36)
                    if let number { Text(String(number)).font(.system(size: 13, weight: .semibold, design: .monospaced)).foregroundStyle(Theme.thingText) }
                }
            }
            .frame(width: 74, height: 76)
            .shadow(color: .black.opacity(0.18), radius: 2, y: 2)
    }
}

/// The hole of a network socket: a box with two steps at the bottom.
private struct Socket: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(roundedRect: CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height * 0.66), cornerRadius: 3)
        p = p.union(Path(roundedRect: CGRect(x: r.minX + r.width * 0.16, y: r.minY, width: r.width * 0.68, height: r.height * 0.84), cornerRadius: 2))
        return p.union(Path(roundedRect: CGRect(x: r.minX + r.width * 0.3, y: r.minY, width: r.width * 0.4, height: r.height), cornerRadius: 2))
    }
}

/// What holds it, on its corner. 46 by 46 points.
struct HolderIcon: View {
    let holder: SceneSpec.Holder
    let more: Int
    static let size: CGFloat = 46

    var body: some View {
        Group {
            switch holder {
            case .app(let path): Image(nsImage: SceneIcons.app(path)).resizable()
            case .terminal: tile("terminal.fill", Theme.tileDark)
            case .system: tile("gearshape.fill", Theme.tileGrey)
            case .lock: tile("lock.fill", Theme.tileGrey)
            case .hand: tile("hand.raised.fill", Theme.tileGrey)
            }
        }
        .frame(width: Self.size, height: Self.size)
        .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
        .overlay(alignment: .bottomTrailing) {
            if more > 0 {
                Text("+\(more)").font(.system(size: 11, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(Theme.onBadge)
                    .padding(.horizontal, 5).frame(minWidth: 20, minHeight: 18).background(Theme.badge, in: .capsule).offset(x: 6, y: 4)
            }
        }
    }

    /// As large as an app icon looks, which has an empty edge around it.
    private func tile(_ symbol: String, _ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 9.5, style: .continuous).fill(color)
            .overlay { Image(systemName: symbol).font(.system(size: 20, weight: .medium)).foregroundStyle(.white) }
            .padding(4)
    }
}
