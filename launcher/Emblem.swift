// The sign of each expansion, drawn here: a pagoda, a gate with the spear, the smoking mirror, antlers and wheat.
import SwiftUI

struct Emblem: Shape {
    let pack: String  // its Steam number

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let drawn = switch pack {
        case "2991170": pagoda
        case "2991180": gate
        case "4197940": mirror
        case "2991190": antlers
        default: wheat
        }
        return drawn.applying(.init(translationX: rect.midX - side / 2, y: rect.midY - side / 2).scaledBy(x: side / 100, y: side / 100))
    }

    // On a square of 100.
    private func line(_ width: CGFloat, _ draw: (inout Path) -> Void) -> Path {
        var p = Path(); draw(&p)
        return p.strokedPath(.init(lineWidth: width, lineCap: .round, lineJoin: .round))
    }
    private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path { Path(CGRect(x: x, y: y, width: w, height: h)) }
    private func both(_ half: Path) -> Path { half.union(half.applying(.init(translationX: 100, y: 0).scaledBy(x: -1, y: 1))) }

    private var pagoda: Path {
        func roof(_ y: CGFloat, _ half: CGFloat, _ top: CGFloat) -> Path {  // the eaves turn up
            var p = Path()
            p.move(to: .init(x: 50 - top, y: y - 13))
            p.addQuadCurve(to: .init(x: 50 - half, y: y - 3), control: .init(x: 50 - top - 4, y: y - 1))
            p.addQuadCurve(to: .init(x: 50 - half + 9, y: y + 4), control: .init(x: 50 - half + 1, y: y + 3))
            p.addLine(to: .init(x: 50 + half - 9, y: y + 4))
            p.addQuadCurve(to: .init(x: 50 + half, y: y - 3), control: .init(x: 50 + half - 1, y: y + 3))
            p.addQuadCurve(to: .init(x: 50 + top, y: y - 13), control: .init(x: 50 + top + 4, y: y - 1))
            p.closeSubpath()
            return p
        }
        func hall(_ y: CGFloat, _ half: CGFloat, _ tall: CGFloat, _ windows: [CGFloat]) -> Path {
            windows.reduce(box(50 - half, y, 2 * half, tall)) { $0.subtracting(box($1 - 2.5, y + 2.5, 5, tall)) }
        }
        return box(48, 3, 4, 14).union(roof(28, 27, 4)).union(hall(35, 14, 6, [44, 56])).union(roof(51, 35, 13))
            .union(hall(58, 22, 7, [37, 50, 63])).union(roof(75, 44, 21))
            .union(hall(82, 30, 9, [30]).subtracting(box(43, 84, 14, 9)).subtracting(box(67.5, 84.5, 5, 9))).union(box(14, 93, 72, 5))
    }
    private var gate: Path {
        var beam = Path()
        beam.move(to: .init(x: 4, y: 22)); beam.addQuadCurve(to: .init(x: 96, y: 22), control: .init(x: 50, y: 33))
        beam.addLine(to: .init(x: 92, y: 34)); beam.addQuadCurve(to: .init(x: 8, y: 34), control: .init(x: 50, y: 42)); beam.closeSubpath()
        var post = Path()
        post.move(to: .init(x: 22, y: 41)); post.addLine(to: .init(x: 30, y: 42)); post.addLine(to: .init(x: 27, y: 97)); post.addLine(to: .init(x: 16, y: 97)); post.closeSubpath()
        var blade = Path()
        blade.move(to: .init(x: 50, y: 1)); blade.addQuadCurve(to: .init(x: 57, y: 27), control: .init(x: 60, y: 15)); blade.addLine(to: .init(x: 43, y: 27))
        blade.addQuadCurve(to: .init(x: 50, y: 1), control: .init(x: 40, y: 15)); blade.closeSubpath()
        let spear = blade.union(box(47.5, 27, 5, 70)), around = blade.union(box(43.5, 20, 13, 80)).union(line(7) { $0.addPath(blade) })
        return both(post).union(beam).union(box(12, 50, 76, 7)).subtracting(around).union(spear)
    }
    private var mirror: Path {
        func disc(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: 50 - r, y: 50 - r, width: 2 * r, height: 2 * r)) }
        var rays = Path()
        for i in 0..<8 {  // stepped, as on their temples
            let turn = CGAffineTransform(translationX: 50, y: 50).rotated(by: Double(i) * .pi / 4)
            rays.addPath(box(-9, -41, 18, 6).union(box(-5.5, -46, 11, 6)).union(box(-2.2, -50, 4.4, 6)), transform: turn)
        }
        let smoke = line(4.6) { p in  // the scroll that comes out of it
            p.move(to: .init(x: 40, y: 63)); p.addCurve(to: .init(x: 58, y: 40), control1: .init(x: 62, y: 66), control2: .init(x: 67, y: 47))
            p.addCurve(to: .init(x: 47, y: 50), control1: .init(x: 50, y: 34), control2: .init(x: 41, y: 43))
            p.addQuadCurve(to: .init(x: 54, y: 50), control: .init(x: 50.5, y: 54))
        }
        return rays.union(disc(33).subtracting(disc(25))).union(smoke)
    }
    private var antlers: Path {
        both(line(6) { p in
            p.move(to: .init(x: 45, y: 62)); p.addCurve(to: .init(x: 14, y: 8), control1: .init(x: 34, y: 48), control2: .init(x: 2, y: 44))
            p.move(to: .init(x: 34, y: 49)); p.addQuadCurve(to: .init(x: 40, y: 22), control: .init(x: 42, y: 38))
            p.move(to: .init(x: 18, y: 38)); p.addQuadCurve(to: .init(x: 27, y: 12), control: .init(x: 28, y: 26))
            p.move(to: .init(x: 13, y: 30)); p.addQuadCurve(to: .init(x: 3, y: 18), control: .init(x: 5, y: 27))
        }).union({
            var head = Path()
            head.move(to: .init(x: 40, y: 60)); head.addLine(to: .init(x: 60, y: 60)); head.addQuadCurve(to: .init(x: 55, y: 95), control: .init(x: 62, y: 74))
            head.addQuadCurve(to: .init(x: 45, y: 95), control: .init(x: 50, y: 101)); head.addQuadCurve(to: .init(x: 40, y: 60), control: .init(x: 38, y: 74)); head.closeSubpath()
            return head
        }()).union(both(Path { p in
            p.move(to: .init(x: 38, y: 62)); p.addQuadCurve(to: .init(x: 18, y: 64), control: .init(x: 27, y: 56)); p.addQuadCurve(to: .init(x: 39, y: 71), control: .init(x: 27, y: 74)); p.closeSubpath()
        }))
    }
    private var wheat: Path {
        func grain(_ x: CGFloat, _ y: CGFloat, _ turn: Double) -> Path {
            var p = Path()
            p.move(to: .init(x: 0, y: 0)); p.addQuadCurve(to: .init(x: 0, y: -21), control: .init(x: 11, y: -10)); p.addQuadCurve(to: .init(x: 0, y: 0), control: .init(x: -11, y: -10))
            return p.applying(.init(translationX: x, y: y).rotated(by: turn))
        }
        var ear = grain(50, 23, 0).union(box(48, 24, 4, 74))
        for i in 0..<4 { ear = ear.union(both(grain(46, 38 + CGFloat(i) * 14.5, -0.72))) }
        return ear.union(both(line(4) { p in p.move(to: .init(x: 50, y: 97)); p.addQuadCurve(to: .init(x: 20, y: 74), control: .init(x: 26, y: 94)) }))
    }
}
