import SwiftUI

/// Plunk is drawn on a grid of 100 by 116 points. The cup stands on the bottom edge.
enum PlunkGrid {
    static let size = CGSize(width: 100, height: 116)
    static let handle = CGRect(x: 44.5, y: 4, width: 11, height: 58)
    static let knob = CGRect(x: 41, y: 1, width: 18, height: 13)
    static let collar = CGRect(x: 38, y: 50, width: 24, height: 13)
    static let lip = CGRect(x: 7, y: 99, width: 86, height: 16)
    static let eyes = [CGPoint(x: 37, y: 82), CGPoint(x: 63, y: 82)]
    static let mouth = CGPoint(x: 50, y: 90)

    static var dome: Path {
        Path { p in
            p.move(to: CGPoint(x: 13, y: 104))
            p.addCurve(to: CGPoint(x: 50, y: 55), control1: CGPoint(x: 13, y: 74), control2: CGPoint(x: 29, y: 55))
            p.addCurve(to: CGPoint(x: 87, y: 104), control1: CGPoint(x: 71, y: 55), control2: CGPoint(x: 87, y: 74))
            p.closeSubpath()
        }
    }

    /// One colour, for the menu bar. Everything is thicker, so it can be read at 18 points.
    static var silhouette: Path {
        var p = Path()
        p.addRoundedRect(in: CGRect(x: 42, y: 1, width: 16, height: 62), cornerSize: CGSize(width: 8, height: 8))
        p = p.union(dome).union(Path(roundedRect: lip.insetBy(dx: -4, dy: -1), cornerRadius: 8))
        for eye in eyes { p = p.subtracting(Path(ellipseIn: CGRect(x: eye.x - 7.5, y: eye.y - 8, width: 15, height: 17))) }
        return p
    }
}

/// A smile at 1, a straight line at 0, a sad mouth at -1.
struct Mouth: Shape {
    var curve: CGFloat
    var animatableData: CGFloat { get { curve } set { curve = newValue } }

    func path(in rect: CGRect) -> Path {
        Path { p in
            // Bigger feelings make a wider mouth. Two control points keep it round instead of pointed.
            let wide = rect.width / 2 * (0.8 + abs(curve) * 0.4)
            // The corners hardly move, or a big smile would run into the eyes.
            let y = rect.midY - curve * 1.5, low = rect.midY + rect.height * curve * 0.95
            p.move(to: CGPoint(x: rect.midX - wide, y: y))
            p.addCurve(to: CGPoint(x: rect.midX + wide, y: y), control1: CGPoint(x: rect.midX - wide * 0.75, y: low), control2: CGPoint(x: rect.midX + wide * 0.75, y: low))
        }
    }
}

/// Every way Plunk can stand. All values animate.
struct PlunkPose: Equatable {
    var tilt = 0.0
    /// Above 0 is pressed down, below 0 is stretched up.
    var squash = 0.0
    var lift = 0.0
    var look = CGSize.zero
    var eyes = 1.0
    var smile = 0.45
    /// Turns the face back when the body is tilted a lot, so it can still be read.
    var faceTurn = 0.0
    /// The little lines around a pop.
    var burst = 0.0
}

/// Plunk standing still in one pose. Used by the panel and the app icon.
struct PlunkFigure: View {
    var pose = PlunkPose()

    var body: some View {
        ZStack(alignment: .topLeading) {
            Group {
                RoundedRectangle(cornerRadius: 5).fill(Theme.wood).frame(PlunkGrid.handle)
                RoundedRectangle(cornerRadius: 6).fill(Theme.wood).frame(PlunkGrid.knob)
                Rectangle().fill(.black.opacity(0.12)).frame(CGRect(x: 51.5, y: 14, width: 4, height: 40))
            }
            .offset(y: pose.squash * 22)
            cup.scaleEffect(x: 1 + pose.squash * 0.2, y: 1 - pose.squash * 0.36, anchor: .bottom)
        }
        .frame(width: PlunkGrid.size.width, height: PlunkGrid.size.height, alignment: .topLeading)
        .overlay(alignment: .topLeading) { burst }
        .rotationEffect(.degrees(pose.tilt), anchor: UnitPoint(x: 0.5, y: 0.8))
        .offset(y: -pose.lift)
    }

    private var cup: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 5).fill(Theme.cupShade).frame(PlunkGrid.collar)
            PlunkGrid.dome.fill(Theme.cup)
            // A soft shine, so it looks like rubber.
            Path { $0.addArc(center: CGPoint(x: 50, y: 96), radius: 31, startAngle: .degrees(196), endAngle: .degrees(236), clockwise: false) }
                .stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 5, lineCap: .round))
            face.rotationEffect(.degrees(pose.faceTurn), anchor: UnitPoint(x: 0.5, y: 85 / PlunkGrid.size.height))
            RoundedRectangle(cornerRadius: 7).fill(Theme.cupShade).frame(PlunkGrid.lip)
        }
        .frame(width: PlunkGrid.size.width, height: PlunkGrid.size.height, alignment: .topLeading)
    }

    private var face: some View {
        ZStack(alignment: .topLeading) {
            ForEach(PlunkGrid.eyes, id: \.x) { eye in
                Circle().fill(Theme.face).frame(CGRect(x: eye.x - 4.5, y: eye.y - 4.5, width: 9, height: 9)).scaleEffect(pose.eyes, anchor: UnitPoint(x: eye.x / 100, y: eye.y / PlunkGrid.size.height))
            }
            Mouth(curve: pose.smile).stroke(Theme.face, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(CGRect(x: PlunkGrid.mouth.x - 7, y: PlunkGrid.mouth.y - 4, width: 14, height: 8))
        }
        .frame(width: PlunkGrid.size.width, height: PlunkGrid.size.height, alignment: .topLeading)
        .offset(pose.look)
    }

    private var burst: some View {
        Path { p in
            for angle in [202.0, 223, 244, 296, 317, 338] {
                let a = angle * .pi / 180, from = 54 + pose.burst * 6, to = from + 11 * pose.burst
                p.move(to: CGPoint(x: 50 + cos(a) * from, y: 92 + sin(a) * from))
                p.addLine(to: CGPoint(x: 50 + cos(a) * to, y: 92 + sin(a) * to))
            }
        }
        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
        .opacity(pose.burst)
    }
}

private extension View {
    func frame(_ r: CGRect) -> some View { frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY) }
}
