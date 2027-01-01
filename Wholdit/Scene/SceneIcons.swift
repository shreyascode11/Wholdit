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
        let icon = FileManager.default.fileExists(atPath: url.path) ? NSWorkspace.shared.icon(forFile: url.resolvingSymlinksInPath().path) : other()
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
            case .warmMac: mac.overlay(alignment: .top) { heat.offset(y: -15) }
            case .sensor(let sensor): mac.overlay(alignment: .top) { light(sensor) }
            case .speaker: speaker
            case .key(let isDown): key(isDown)
            case .wifi: wifi
            case .port(let number): port(number)
            }
        }
        .frame(width: Self.size, height: Self.size)
    }

    private var body3D: LinearGradient { LinearGradient(colors: [Theme.thingLight, Theme.thing], startPoint: .top, endPoint: .bottom) }

    private var mac: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 6).fill(Theme.thingDark)
                .overlay { RoundedRectangle(cornerRadius: 3).fill(LinearGradient(colors: [Theme.screenLight, Theme.screen], startPoint: .topLeading, endPoint: .bottomTrailing)).overlay { glare }.padding(4) }
                .gloss(.rect(cornerRadius: 6), shine: 0.35, shadow: 0).frame(width: 68, height: 46)
            FlatTopped(top: 1, bottom: 6, fill: AnyShapeStyle(body3D))
                .overlay(alignment: .top) { FlatTopped(top: 0, bottom: 3, fill: AnyShapeStyle(Theme.thingShade)).frame(width: 16, height: 3) }
                .frame(width: 86, height: 8)
        }
        .shadow(color: .black.opacity(0.18), radius: 2, y: 2)
    }

    /// Warm air that rises. It stands still, so there is nothing to switch off for Reduce Motion.
    private var heat: some View {
        HStack(spacing: 9) { ForEach(0..<3, id: \.self) { i in WarmAir().stroke(Theme.tileWarm, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).frame(width: 5, height: i == 1 ? 12 : 9) } }.frame(height: 12, alignment: .bottom)
    }

    /// Next to the camera, in the colour that macOS uses for it.
    private func light(_ sensor: Sensor?) -> some View {
        let color = sensor.map(Theme.light) ?? Theme.thingShade
        return Circle().fill(color).frame(width: 7, height: 7).background { Circle().fill(color.opacity(sensor == nil ? 0 : 0.35)).frame(width: 17, height: 17) }.offset(y: 5)
    }

    /// Light that falls across a screen.
    private var glare: some View {
        Path { p in p.addLines([CGPoint(x: 0, y: 0), CGPoint(x: 34, y: 0), CGPoint(x: 12, y: 38), CGPoint(x: 0, y: 38)]) }.fill(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom)).clipShape(.rect(cornerRadius: 3))
    }

    private var speaker: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(body3D).overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.thingShade.opacity(0.6), lineWidth: 1) }.gloss(.rect(cornerRadius: 14, style: .continuous), shadow: 0)
            .overlay {
                VStack(spacing: 6) { cone(18); cone(36) }
            }
            .frame(width: 56, height: 80)
            .shadow(color: .black.opacity(0.18), radius: 2, y: 2)
    }
    private func cone(_ size: CGFloat) -> some View {
        Circle().fill(Theme.thingDark).overlay { Circle().strokeBorder(Theme.thingShade, lineWidth: 2) }
            .overlay { Circle().fill(RadialGradient(colors: [Theme.thingLight, Theme.thingShade], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.2)).frame(width: size * 0.36, height: size * 0.36) }
            .overlay { Ellipse().fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom)).frame(width: size * 0.7, height: size * 0.4).offset(y: -size * 0.22) }
            .frame(width: size, height: size)
    }

    /// The Command key, seen from above. Its face lies lower while it is down.
    private func key(_ isDown: Bool) -> some View {
        let side = RoundedRectangle(cornerRadius: 17, style: .continuous), face = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return side.fill(LinearGradient(colors: [Theme.thing, Theme.thingShade], startPoint: .top, endPoint: .bottom)).overlay { side.strokeBorder(Theme.thingShade.opacity(0.6), lineWidth: 1) }
            .overlay(alignment: .top) {
                face.fill(body3D).gloss(face, shine: 0.6, shadow: isDown ? 0 : 0.15)
                    .overlay { Image(systemName: "command").font(.system(size: 30, weight: .semibold)).foregroundStyle(Theme.thingText) }
                    .frame(width: 62, height: 58).offset(y: isDown ? 9 : 4)
            }
            .frame(width: 78, height: 74)
            .shadow(color: .black.opacity(0.18), radius: 2, y: 2)
    }

    /// A small router, with the Wi-Fi symbol on it.
    private var wifi: some View {
        let box = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return box.fill(body3D).overlay { box.strokeBorder(Theme.thingShade.opacity(0.6), lineWidth: 1) }.gloss(box, shadow: 0)
            .overlay { Image(systemName: "wifi").font(.system(size: 40, weight: .semibold)).foregroundStyle(Theme.thingText) }
            .frame(width: 78, height: 76)
            .shadow(color: .black.opacity(0.18), radius: 2, y: 2)
    }

    /// A socket in a wall plate, with the number under it.
    private func port(_ number: UInt16?) -> some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous).fill(body3D).overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.thingShade.opacity(0.6), lineWidth: 1) }.gloss(.rect(cornerRadius: 18, style: .continuous), shadow: 0)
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

/// One line in the form of an S.
private struct WarmAir: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.midX, y: r.minY), control1: CGPoint(x: r.minX - r.width, y: r.minY + r.height * 0.6), control2: CGPoint(x: r.maxX + r.width, y: r.minY + r.height * 0.4))
        return p
    }
}

/// The hole of a network socket: a box with two steps at the bottom.
private struct Socket: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(roundedRect: CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height * 0.66), cornerRadius: 3)
        p.addPath(Path(roundedRect: CGRect(x: r.minX + r.width * 0.16, y: r.minY, width: r.width * 0.68, height: r.height * 0.84), cornerRadius: 2))
        p.addPath(Path(roundedRect: CGRect(x: r.minX + r.width * 0.3, y: r.minY, width: r.width * 0.4, height: r.height), cornerRadius: 2))
        return p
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
            case .terminal: SymbolTile(symbol: "terminal.fill", tint: .dark, size: Self.size)
            case .system: SymbolTile(symbol: "gearshape.fill", size: Self.size)
            case .lock: SymbolTile(symbol: "lock.fill", size: Self.size)
            case .hand: SymbolTile(symbol: "hand.raised.fill", size: Self.size)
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
}
