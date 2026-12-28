// The game being translated: a slab full of Egyptian hieroglyphs. In reading order each one lights up and becomes a letter,
// and the letters are the names of the game's major gods. It is as far as the preparation is; when all of it reads, it is
// done. The signs are Unicode's, drawn with the font of macOS for them; nothing comes from the game.
import SwiftUI

private let gods = ["ZEUS", "ISIS", "ODIN", "GAIA", "FUXI", "HADES", "RA", "THOR", "KRONOS", "NÜWA", "FREYR", "SET", "LOKI", "ORANOS", "SUSANOO",
                    "POSEIDON", "DEMETER", "SHENNONG", "AMATERASU", "TSUKUYOMI", "QUETZALCOATL", "TEZCATLIPOCA", "HUITZILOPOCHTLI"]
private let signs = Array("𓂀𓋹𓆣𓅓𓇋𓃭𓈖𓆑𓇳𓅃𓊽𓎟𓆄𓃥𓂋𓆸𓊛𓅞𓋴𓃒𓇼𓆗𓉐𓅱𓌀𓆤𓂧𓀭𓏏𓆓").map(String.init)

struct Inscription: View {
    let skin: LauncherSkin, done: Double
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.isWorking) private var isWorking
    @Environment(\.displayScale) private var scale
    @State private var pace = Pace()

    var body: some View {
        let moves = isWorking && !still
        GeometryReader { g in
            let slab = Slab(g.size)
            let cut = Cutter.shared.pictures(for: slab, skin: skin, scale: scale)
            TimelineView(.animation(minimumInterval: 1 / 24, paused: !moves)) { time in
                Canvas(opaque: false, rendersAsynchronously: false) { c, _ in
                    let now = time.date.timeIntervalSinceReferenceDate
                    draw(slab, cut, moves ? pace.follow(done, at: now) : done, moves ? now : nil, &c)
                }
            }
        }
        .background { Carved(.well) }
        .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }

    /// Each sign goes from carved to lit, and from lit to its letter, while the work passes over it.
    private func draw(_ slab: Slab, _ cut: Cutter.Pictures, _ done: Double, _ now: Double?, _ c: inout GraphicsContext) {
        let band = 4.0, breath = now.map { sin($0 * 2 * .pi / 5) * 0.45 } ?? 0  // where it is now, it comes and goes
        let front = done <= 0 ? 0 : done >= 1 ? .infinity : done * Double(slab.cells.count) + band / 2 + breath
        let torch = now.map { ($0 / 9).truncatingRemainder(dividingBy: 1) * (slab.size.width + 400) - 200 }  // a light that walks by
        for (i, cell) in slab.cells.enumerated() {
            let p = min(1, max(0, (front - Double(i)) / band))
            let lit = smooth(p / 0.45), read = cell.letter == nil ? 0 : smooth((p - 0.5) / 0.5)
            let near = torch.map { exp(-pow((cell.frame.midX - $0) / 90, 2)) * 0.30 } ?? 0
            func put(_ image: CGImage?, _ amount: Double) {
                guard let image, amount > 0.004 else { return }
                c.opacity = amount
                c.draw(Image(decorative: image, scale: scale), in: cell.frame.insetBy(dx: -Cutter.margin, dy: -Cutter.margin))
            }
            put(cut.carved[cell.sign], 1 - max(lit, read))
            put(cut.lit[cell.sign], max(lit * (1 - read), near * (1 - lit)))
            if let letter = cell.letter { put(cut.lit[letter], read) }
        }
    }
    private func smooth(_ x: Double) -> Double { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }
}

/// The preparation advances in jumps; the light does not.
@MainActor private final class Pace {
    private var shown: Double?, last = 0.0
    func follow(_ done: Double, at now: Double) -> Double {
        let from = shown ?? done, next = from + (done - from) * (1 - exp(-min(0.1, max(0, now - last)) / 0.8))
        shown = next; last = now
        return next
    }
}

/// Which sign goes where, and the letter it hides. A name is never cut between two rows; what is left over stays a sign.
private struct Slab: Equatable {
    struct Cell: Equatable { let frame: CGRect, sign: String, letter: String? }
    let size: CGSize, side: CGFloat
    private(set) var cells: [Cell] = []

    init(_ size: CGSize) {
        self.size = size
        let room = CGSize(width: size.width - 36, height: size.height - 28)
        let rows = max(1, Int((room.height / 46).rounded())), columns = max(1, Int((room.width / 37).rounded()))
        let wide = room.width / CGFloat(columns), tall = room.height / CGFloat(rows)
        side = min(wide, tall)
        guard room.width > 40, room.height > 30 else { return }
        var left = gods[...], n = 0
        for row in 0..<rows {
            var line: [Character?] = []
            while true {  // the next name that fits
                if left.isEmpty { left = gods[...] }
                guard let i = left.firstIndex(where: { $0.count + (line.isEmpty ? 0 : 1) <= columns - line.count }) else { break }
                if !line.isEmpty { line.append(nil) }
                line += left[i].map { $0 }
                left = ArraySlice(left[..<i] + left[(i + 1)...])
            }
            let before = (columns - line.count) / 2
            line = Array(repeating: nil, count: before) + line + Array(repeating: nil, count: max(0, columns - line.count - before))
            for (column, letter) in line.enumerated() {
                cells.append(Cell(frame: CGRect(x: 18 + CGFloat(column) * wide + (wide - side) / 2, y: 14 + CGFloat(row) * tall + (tall - side) / 2, width: side, height: side),
                                  sign: signs[(n * 7 + row * 3) % signs.count], letter: letter.map { String($0) }))
                n += 1
            }
        }
    }
}

/// The font's lines are thin for a chisel, and some signs are wider than their place.
private struct Sign: View {
    let text: String, side: CGFloat
    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { i in
                Text(text).font(.custom("NotoSansEgyptianHieroglyphs-Regular", fixedSize: side * 0.78)).lineLimit(1).minimumScaleFactor(0.4)
                    .frame(width: side * 0.9).offset(x: cos(Double(i) * .pi / 4) * 0.45, y: sin(Double(i) * .pi / 4) * 0.45)
            }
        }
        .compositingGroup()
    }
}

/// Every sign is drawn once, carved and lit, and kept.
@MainActor private final class Cutter {
    static let shared = Cutter(), margin: CGFloat = 8
    struct Pictures { var carved: [String: CGImage] = [:], lit: [String: CGImage] = [:] }
    private var kept: (Slab, CGFloat, Font, Pictures)?

    func pictures(for slab: Slab, skin: LauncherSkin, scale: CGFloat) -> Pictures {
        let letters = skin.heading(slab.side * 0.74)
        if let (s, k, f, p) = kept, s == slab, k == scale, f == letters { return p }
        var p = Pictures()
        for cell in slab.cells {
            let sign = Sign(text: cell.sign, side: slab.side)
            if p.carved[cell.sign] == nil {
                p.carved[cell.sign] = picture(Engraved { sign }, slab.side, scale)
                p.lit[cell.sign] = picture(CutThrough(stone: skin.stone!, glow: 7) { sign }, slab.side, scale)
            }
            if let letter = cell.letter, p.lit[letter] == nil { p.lit[letter] = picture(CutThrough(stone: skin.stone!, glow: 7) { Text(letter).font(letters).fixedSize() }, slab.side, scale) }
        }
        kept = (slab, scale, letters, p)
        return p
    }
    private func picture(_ view: some View, _ side: CGFloat, _ scale: CGFloat) -> CGImage? {
        let r = ImageRenderer(content: view.frame(width: side + 2 * Self.margin, height: side + 2 * Self.margin))
        r.scale = scale
        return r.cgImage
    }
}
