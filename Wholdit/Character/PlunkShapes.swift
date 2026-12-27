import SwiftUI

/// Plunk is drawn on a grid of 100 by 116 points. The cup stands on the bottom edge. Hands may reach outside.
enum PlunkGrid {
    static let size = CGSize(width: 100, height: 116)
    /// The middle of the cup's lower edge, as a part of the whole.
    static let foot = UnitPoint(x: 0.5, y: 115.0 / 116)
    static let handle = CGRect(x: 43.5, y: 6, width: 13, height: 52)
    static let knob = CGRect(x: 39, y: 0, width: 22, height: 15)
    static let collars = [CGRect(x: 38, y: 45, width: 24, height: 9), CGRect(x: 34, y: 51, width: 32, height: 10)]
    static let lip = CGRect(x: 4, y: 100, width: 92, height: 15)
    static let eyes = [CGPoint(x: 35, y: 80), CGPoint(x: 65, y: 80)]
    static let cheeks = [CGPoint(x: 24, y: 90), CGPoint(x: 76, y: 90)]
    static let mouth = CGPoint(x: 50, y: 89)
    static let shoulders = [CGPoint(x: 15, y: 88), CGPoint(x: 85, y: 88)]

    /// A bell that flares out at the bottom, like the rubber of a real plunger.
    static var dome: Path {
        Path { p in
            p.move(to: CGPoint(x: 7, y: 106))
            p.addCurve(to: CGPoint(x: 50, y: 55), control1: CGPoint(x: 15, y: 94), control2: CGPoint(x: 5, y: 55))
            p.addCurve(to: CGPoint(x: 93, y: 106), control1: CGPoint(x: 95, y: 55), control2: CGPoint(x: 85, y: 94))
            p.closeSubpath()
        }
    }

    /// One colour, for the menu bar. Everything is thicker, so it can be read at 18 points.
    static func drawSilhouette(in context: CGContext) {
        context.beginTransparencyLayer(auxiliaryInfo: nil) // the eyes are holes in Plunk, not in what lies behind
        for part in [Path(roundedRect: CGRect(x: 41, y: 1, width: 18, height: 62), cornerRadius: 9), dome, Path(roundedRect: lip.insetBy(dx: -4, dy: -1), cornerRadius: 8)] {
            context.addPath(part.cgPath)
            context.fillPath()
        }
        context.setBlendMode(.clear)
        for eye in eyes { context.fillEllipse(in: CGRect(x: eye.x - 7.5, y: eye.y - 8, width: 15, height: 18)) }
        context.endTransparencyLayer()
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

/// A laughing mouth: straight on top, round below.
private struct Laugh: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY + 1))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + 1), control: CGPoint(x: r.midX, y: r.minY + 2.5))
            p.addCurve(to: CGPoint(x: r.minX, y: r.minY + 1), control1: CGPoint(x: r.maxX, y: r.maxY + 3), control2: CGPoint(x: r.minX, y: r.maxY + 3))
        }
    }
}

/// The left one of two eyes that are squeezed shut.
private struct Squeeze: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        }
    }
}

/// From the shoulder to wherever the hand is, with a soft elbow.
private struct Arm: Shape {
    let shoulder: CGPoint
    var hand: CGPoint
    var animatableData: AnimatablePair<CGFloat, CGFloat> { get { .init(hand.x, hand.y) } set { hand = CGPoint(x: newValue.first, y: newValue.second) } }

    func path(in _: CGRect) -> Path {
        Path { p in
            // Elbows go further out for a high reach, or the arms would lie across the face.
            let out = (shoulder.x < 50 ? -1 : 1) * (9 + max(0, shoulder.y - hand.y - 35) * 1.6)
            p.move(to: shoulder)
            p.addQuadCurve(to: hand, control: CGPoint(x: (shoulder.x + hand.x) / 2 + out, y: (shoulder.y + hand.y) / 2 + 5))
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
    /// 1 is open, 0 is closed.
    var lids = 1.0
    /// Happy closed eyes instead of open ones.
    var joy = 0.0
    var smile = 0.45
    /// Eyes squeezed shut, like > and <.
    var strain = 0.0
    /// How far the mouth is open.
    var laugh = 0.0
    /// Above 0 is raised, below 0 is worried.
    var brows = 0.0
    var left = CGPoint(x: -1, y: 99)
    var right = CGPoint(x: 101, y: 99)
    /// The magnifying glass in the right hand, and where it leans.
    var glass = 0.0
    var glassAngle = -42.0
    /// The finger of the right hand. At 0 degrees it points down.
    var point = 0.0
    var pointAngle = 12.0
    /// The little lines around a pop.
    var burst = 0.0
    /// Only on the ground.
    var shadow = 1.0
}

/// Plunk standing still in one pose. Used by the panel and the app icon.
struct PlunkFigure: View {
    var pose = PlunkPose()
    var gaze = CGSize.zero
    /// Off for the smallest icons, where arms are only noise.
    var showsArms = true

    var body: some View {
        ZStack(alignment: .topLeading) {
            stick.offset(y: pose.squash * 22)
            ZStack(alignment: .topLeading) { cup; if showsArms { arms } }.scaleEffect(x: 1 + pose.squash * 0.2, y: 1 - pose.squash * 0.36, anchor: .bottom)
        }
        .frame(width: PlunkGrid.size.width, height: PlunkGrid.size.height, alignment: .topLeading)
        .overlay(alignment: .topLeading) { burst }
        .rotationEffect(.degrees(pose.tilt), anchor: UnitPoint(x: 0.5, y: 0.9))
        .offset(y: -pose.lift)
        .background(alignment: .topLeading) {
            // Stays on the ground, and gets smaller when Plunk hops.
            Ellipse().fill(.black.opacity(0.16)).blur(radius: 2).frame(CGRect(x: 6, y: 111, width: 88, height: 8)).scaleEffect(1 - min(0.6, pose.lift / 40), anchor: .bottom).opacity(pose.shadow)
        }
    }

    private var stick: some View {
        ZStack(alignment: .topLeading) {
            Group {
                RoundedRectangle(cornerRadius: 4).frame(PlunkGrid.handle)
                RoundedRectangle(cornerRadius: 7).frame(PlunkGrid.knob)
            }
            .foregroundStyle(LinearGradient(colors: [Theme.wood, Theme.wood, Theme.woodShade], startPoint: UnitPoint(x: 0.4, y: 0), endPoint: UnitPoint(x: 0.6, y: 0)))
            Capsule().fill(.white.opacity(0.35)).frame(CGRect(x: 43, y: 3.5, width: 7, height: 3))
        }
        .frame(width: PlunkGrid.size.width, height: PlunkGrid.size.height, alignment: .topLeading)
    }

    private var cup: some View {
        ZStack(alignment: .topLeading) {
            ForEach(PlunkGrid.collars, id: \.minY) { RoundedRectangle(cornerRadius: 4.5).fill(Theme.cupShade).frame($0) }
            PlunkGrid.dome.fill(RadialGradient(stops: [.init(color: Theme.cupLight, location: 0), .init(color: Theme.cup, location: 0.5), .init(color: Theme.cupShade, location: 1)],
                                               center: UnitPoint(x: 0.34, y: 0.58), startRadius: 0, endRadius: 74))
            // Light that shines through from below, and a bright edge, so it looks like glossy glass.
            PlunkGrid.dome.fill(RadialGradient(colors: [Theme.cupLight.opacity(0.75), Theme.cupLight.opacity(0)], center: UnitPoint(x: 0.68, y: 0.92), startRadius: 0, endRadius: 34))
            PlunkGrid.dome.stroke(LinearGradient(stops: [.init(color: .white.opacity(0.75), location: 0.45), .init(color: .white.opacity(0.1), location: 0.7), .init(color: .white.opacity(0.3), location: 1)], startPoint: .top, endPoint: .bottom), lineWidth: 2).clipShape(PlunkGrid.dome)
            Ellipse().fill(LinearGradient(colors: [.white.opacity(0.62), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom)).frame(CGRect(x: 27, y: 58.5, width: 46, height: 14))
            Path { $0.addArc(center: CGPoint(x: 50, y: 92), radius: 32, startAngle: .degrees(206), endAngle: .degrees(238), clockwise: false) }
                .stroke(.white.opacity(0.65), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            face
            RoundedRectangle(cornerRadius: 7.5).fill(Theme.cupShade).frame(PlunkGrid.lip)
            Capsule().fill(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.15)], startPoint: .leading, endPoint: .trailing)).frame(CGRect(x: 11, y: 102, width: 78, height: 3))
        }
        .frame(width: PlunkGrid.size.width, height: PlunkGrid.size.height, alignment: .topLeading)
    }

    private var face: some View {
        ZStack(alignment: .topLeading) {
            ForEach(PlunkGrid.cheeks, id: \.x) { Ellipse().fill(Theme.blush).frame(CGRect(x: $0.x - 5.5, y: $0.y - 3, width: 11, height: 6)) }
            ForEach(PlunkGrid.eyes, id: \.x) { eye in
                let center = UnitPoint(x: eye.x / PlunkGrid.size.width, y: eye.y / PlunkGrid.size.height)
                ZStack(alignment: .topLeading) {
                    Ellipse().fill(Theme.face).frame(CGRect(x: eye.x - 5.5, y: eye.y - 6.5, width: 11, height: 13))
                    Circle().fill(.white).frame(CGRect(x: eye.x - 3.5, y: eye.y - 4.5, width: 4.5, height: 4.5))
                    Circle().fill(.white.opacity(0.7)).frame(CGRect(x: eye.x + 1, y: eye.y + 2, width: 2.2, height: 2.2))
                }
                .scaleEffect(x: pose.eyes, y: pose.eyes * max(0.12, pose.lids), anchor: center).opacity(1 - max(pose.joy, pose.strain))
                Mouth(curve: -1).stroke(Theme.face, style: StrokeStyle(lineWidth: 3.5, lineCap: .round)).frame(CGRect(x: eye.x - 5, y: eye.y - 4, width: 10, height: 9)).opacity(pose.joy)
                Squeeze().stroke(Theme.face, style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round)).frame(CGRect(x: eye.x - 4.5, y: eye.y - 4.5, width: 9, height: 9))
                    .scaleEffect(x: eye.x < 50 ? 1 : -1, anchor: center).opacity(pose.strain)
                Capsule().fill(Theme.face).frame(CGRect(x: eye.x - 4.5, y: eye.y - 13 - pose.brows * 1.5, width: 9, height: 2.6))
                    .rotationEffect(.degrees((eye.x < 50 ? 1 : -1) * min(0, pose.brows) * 20), anchor: UnitPoint(x: center.x, y: (eye.y - 12) / PlunkGrid.size.height)).opacity(min(1, abs(pose.brows)))
            }
            Mouth(curve: pose.smile).stroke(Theme.face, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(CGRect(x: PlunkGrid.mouth.x - 6, y: PlunkGrid.mouth.y - 4, width: 12, height: 8)).opacity(1 - pose.laugh)
            Laugh().fill(Theme.face).overlay { Circle().fill(Theme.cupLight).frame(width: 9, height: 9).offset(y: 5.5).clipShape(Laugh()) }
                .frame(CGRect(x: PlunkGrid.mouth.x - 8, y: PlunkGrid.mouth.y - 5, width: 16, height: 11))
                .scaleEffect(x: 0.6 + pose.laugh * 0.4, y: max(0.1, pose.laugh), anchor: UnitPoint(x: 0.5, y: (PlunkGrid.mouth.y - 4) / PlunkGrid.size.height)).opacity(pose.laugh)
        }
        .frame(width: PlunkGrid.size.width, height: PlunkGrid.size.height, alignment: .topLeading)
        .offset(x: pose.look.width + gaze.width, y: pose.look.height + gaze.height)
    }

    private var arms: some View {
        ZStack(alignment: .topLeading) {
            magnifier.scaleEffect(0.5 + pose.glass * 0.7).opacity(pose.glass).position(x: pose.right.x, y: pose.right.y)
            // The finger, under the hand.
            Capsule().fill(Theme.cupShade).frame(width: 7.5, height: 15).offset(y: 9 * pose.point).rotationEffect(.degrees(pose.pointAngle)).opacity(pose.point).position(x: pose.right.x, y: pose.right.y)
            ForEach([0, 1], id: \.self) { i in
                let hand = i == 0 ? pose.left : pose.right
                Arm(shoulder: PlunkGrid.shoulders[i], hand: hand).stroke(Theme.cupShade, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                Circle().fill(Theme.cup).overlay { Circle().strokeBorder(Theme.cupShade, lineWidth: 1.5) }.frame(width: 14, height: 14).position(hand)
            }
        }
        .frame(width: PlunkGrid.size.width, height: PlunkGrid.size.height, alignment: .topLeading)
    }

    /// Drawn around the hand that holds it. The lens sits up and to the left, over the eye.
    private var magnifier: some View {
        ZStack {
            Capsule().fill(Theme.woodShade).frame(width: 5, height: 20).offset(y: -9)
            Circle().fill(.white.opacity(0.28)).overlay { Circle().strokeBorder(Theme.wood, lineWidth: 3.5) }.frame(width: 31, height: 31).offset(y: -31)
        }
        .rotationEffect(.degrees(pose.glassAngle))
    }

    private var burst: some View {
        Path { p in
            for angle in [219.0, 234, 249, 291, 306, 321] {
                let a = angle * .pi / 180, from = 62 + pose.burst * 6, to = from + 11 * pose.burst
                p.move(to: CGPoint(x: 50 + cos(a) * from, y: 84 + sin(a) * from))
                p.addLine(to: CGPoint(x: 50 + cos(a) * to, y: 84 + sin(a) * to))
            }
        }
        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
        .opacity(pose.burst)
    }
}

private extension View {
    func frame(_ r: CGRect) -> some View { frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY) }
}
