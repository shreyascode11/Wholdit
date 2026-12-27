#if DEBUG
import SwiftUI

/// The app icon, drawn from the same shapes. `scripts/make-icon.sh` turns it into `AppIcon.icns`.
struct AppIconView: View {
    /// Simpler and larger, for lists and Spotlight.
    var isSmall = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous).fill(LinearGradient(colors: [Color(red: 1, green: 0.965, blue: 0.91), Color(red: 0.98, green: 0.89, blue: 0.79)], startPoint: .top, endPoint: .bottom))
            PlunkFigure(pose: isSmall ? PlunkPose(tilt: 8, eyes: 1.5, smile: 1) : PlunkPose(tilt: 6, eyes: 1.12, laugh: 1, left: CGPoint(x: -8, y: 60), right: CGPoint(x: 108, y: 60), burst: 1), showsArms: !isSmall)
                .scaleEffect(isSmall ? 6.4 : 5.2).offset(x: -4, y: isSmall ? 0 : 14)
        }
        .frame(width: 824, height: 824)
        .compositingGroup()
        .shadow(color: .black.opacity(0.28), radius: 12, y: 10)
        .frame(width: 1024, height: 1024)
        .environment(\.colorScheme, .light)
    }

    @MainActor static func write(to folder: URL) {
        for (points, scale) in [16, 32, 128, 256, 512].flatMap({ [($0, 1), ($0, 2)] }) {
            // Drawn large and then made smaller. Drawn small, thin parts fall between the pixels.
            guard #available(macOS 13, *), let large = ImageRenderer(content: AppIconView(isSmall: points <= 32)).cgImage else { continue }
            let pixels = points * scale
            guard let canvas = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
            canvas.interpolationQuality = .high
            canvas.draw(large, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
            guard let image = canvas.makeImage() else { continue }
            let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
            try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent(name))
        }
    }
}
#endif
