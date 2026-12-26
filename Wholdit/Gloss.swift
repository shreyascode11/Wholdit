import SwiftUI

/// The glassy skin: light from above, a bright rim, and a soft shadow. Drawn here instead of with the system's glass, because
/// glass on glass is hard to read and slow, and this looks the same on macOS 14.
struct Gloss<S: InsettableShape>: ViewModifier {
    let shape: S
    /// How strong the light is, from 0 to 1.
    var shine = 1.0
    var shadow = 0.12
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let light = (scheme == .dark ? 0.5 : 1) * shine * (contrast == .increased ? 0.4 : 1)
        content
            .overlay {
                shape.fill(LinearGradient(stops: [.init(color: .white.opacity(0.26 * light), location: 0), .init(color: .white.opacity(0.05 * light), location: 0.48), .init(color: .clear, location: 0.5)], startPoint: .top, endPoint: .bottom))
                    .allowsHitTesting(false)
            }
            .overlay {
                shape.strokeBorder(LinearGradient(stops: [.init(color: .white.opacity(0.85 * light), location: 0), .init(color: .white.opacity(0.12 * light), location: 0.45), .init(color: .white.opacity(0.35 * light), location: 1)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .background { shape.fill(.black).opacity(0.5).blur(radius: 3).offset(y: 1.5).opacity(shadow * 2).mask { Rectangle().padding(-10).overlay { shape.blendMode(.destinationOut) }.compositingGroup() }.allowsHitTesting(false) }
    }
}

extension View {
    func gloss(_ shape: some InsettableShape, shine: Double = 1, shadow: Double = 0.12) -> some View { modifier(Gloss(shape: shape, shine: shine, shadow: shadow)) }
}

/// A symbol on a small coloured tile, like the icons in Settings on an iPhone.
struct SymbolTile: View {
    enum Tint { case accent, grey, dark, warm }
    let symbol: String
    var tint = Tint.grey
    var size: CGFloat = Theme.rowIcon

    var body: some View {
        // As large as an app icon looks, which has an empty edge around it.
        let shape = RoundedRectangle(cornerRadius: size * 0.21, style: .continuous)
        shape.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .overlay { Image(systemName: symbol).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(.white).shadow(color: .black.opacity(0.25), radius: 0.5, y: 0.5).accessibilityHidden(true) }
            .gloss(shape, shine: 0.9, shadow: 0.2)
            .padding(size * 0.07)
            .frame(width: size, height: size).accessibilityHidden(true)
    }
    private var colors: [Color] {
        switch tint {
        case .accent: [Theme.tileTealLight, Theme.tileTeal]
        case .grey: [Theme.tileGreyLight, Theme.tileGrey]
        case .dark: [Theme.tileDarkLight, Theme.tileDark]
        case .warm: [Theme.tileWarmLight, Theme.tileWarm]
        }
    }
}
