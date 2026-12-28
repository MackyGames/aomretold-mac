// While the game is translated: a slab full of Egyptian hieroglyphs. Somewhere in it some of them light up and read as one of
// the game's cheat codes; when another lights up, those go back to being hieroglyphs. There is no order, and how far the
// work is, the bar says. The signs are Unicode's, drawn with the font of macOS for them; nothing comes from the game.
import SwiftUI

/// Typed in the chat of a game that allows them. Only the ones three guides of Retold agree on.
private let codes = [
    "ATM OF EREBUS", "TROJAN HORSE FOR SALE", "JUNK FOOD NIGHT", "MOUNT OLYMPUS", "ENGINEERED GRAIN", "STONKS", "WUV WOO", "TINES OF POWER",
    "O CANADA", "BARKBARKBARKBARKBARK", "TITANOMACHY", "ISIS HEAR MY PLEA", "ATLANTIS REBORN", "SET ASCENDANT", "TINFOIL HAT",
    "WRATH OF CYCLONE", "MR.MONDAY", "DIVINE INTERVENTION", "PANDORAS BOX", "ZENOS PARADOX", "WRATH OF THE GODS", "GOATUNHEIM",
    "FEAR THE FORAGE", "BAWK BAWK BOOM", "LAY OF THE LAND", "UNCERTAINTY AND DOUBT", "THRILL OF VICTORY", "CHANNEL SURFING",
    "L33T SUPA H4X0R", "LETS GO! NOW!", "CONSIDER THE INTERNET", "RED TIDE", "IN DARKEST NIGHT", "RESET BUTTON", "DEVASD", "FOOTY",
    "PIECE CARTS?", "KRO NO!", "BIG PROMO", "MOTHER NATURE", "GREEK TO ME", "N.D. NILE", "OF NORSE NOT!", "HOTLANTIS", "CLEAR SKIES",
]
private let signs = Array("𓂀𓋹𓆣𓅓𓇋𓃭𓈖𓆑𓇳𓅃𓊽𓎟𓆄𓃥𓂋𓆸𓊛𓅞𓋴𓃒𓇼𓆗𓉐𓅱𓌀𓆤𓂧𓀭𓏏𓆓").map(String.init)

struct Inscription: View {
    let skin: LauncherSkin, done: Double
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.isWorking) private var isWorking
    @Environment(\.displayScale) private var scale
    @State private var last = Last()

    private static let turn = 6.0, change = 2.0  // seconds each code has, and how many of them it takes to come out of the rock
    @MainActor private final class Last { var turn: Int? }

    var body: some View {
        let moves = isWorking && !still
        GeometryReader { g in
            let slab = Slab(g.size)
            let cut = Cutter.shared.pictures(for: slab, skin: skin, scale: scale)
            TimelineView(.animation(minimumInterval: 1 / 24, paused: !moves)) { time in
                Canvas { c, _ in
                    let now = time.date.timeIntervalSinceReferenceDate
                    if moves { last.turn = Int(now / Self.turn) }
                    // Still, the last one stays lit. Before anything is done there is none.
                    let turn = last.turn ?? (done > 0 ? Int(done * 100) : nil)
                    draw(slab, cut, turn, moves ? now.truncatingRemainder(dividingBy: Self.turn) : Self.turn, &c)
                }
            }
        }
        .background { Carved(.well) }
        .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }

    private func draw(_ slab: Slab, _ cut: Cutter.Pictures, _ turn: Int?, _ since: Double, _ c: inout GraphicsContext) {
        let coming = turn.map(slab.letters) ?? [:], going = since < Self.change ? turn.map { slab.letters($0 - 1) } ?? [:] : [:]
        for (i, cell) in slab.cells.enumerated() {
            // Each sign takes its own moment, so nothing runs from left to right.
            let p = min(1, max(0, (since - chance(i, turn ?? 0) * 0.8) / (Self.change - 0.8)))
            let letter = coming[i] ?? going[i], q = coming[i] != nil ? p : going[i] != nil ? 1 - p : 0
            let lit = smooth(q / 0.45), read = smooth((q - 0.5) / 0.5)
            func put(_ image: CGImage?, _ amount: Double) {
                guard let image, amount > 0.004 else { return }
                c.opacity = amount
                c.draw(Image(decorative: image, scale: scale), in: cell.frame.insetBy(dx: -Cutter.margin, dy: -Cutter.margin))
            }
            put(cut.carved[cell.sign], (1 - lit) * 0.62)  // quiet, so that the lit ones are what is read
            put(cut.lit[cell.sign], lit * (1 - read))
            if let letter { put(cut.lit[letter], read) }
        }
    }
    private func smooth(_ x: Double) -> Double { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }
}

/// The same number from 0 to 1 for the same two.
private func chance(_ a: Int, _ b: Int) -> Double {
    var x = UInt64(bitPattern: Int64(a &* 73_856_093 ^ b &* 19_349_663)) &+ 0x9E37_79B9_7F4A_7C15
    x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9; x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
    return Double((x ^ (x >> 31)) >> 11) / Double(1 << 53)
}

/// Which sign goes where, and where each code comes out.
private struct Slab: Equatable {
    struct Cell: Equatable { let frame: CGRect, sign: String }
    let side: CGFloat, rows: Int, columns: Int
    private(set) var cells: [Cell] = []

    init(_ size: CGSize) {
        let room = CGSize(width: max(1, size.width - 32), height: max(1, size.height - 26))
        rows = max(1, Int((room.height / 32).rounded())); columns = max(1, Int((room.width / 27).rounded()))
        let wide = room.width / CGFloat(columns), tall = room.height / CGFloat(rows)
        side = min(wide, tall)
        for n in 0..<rows * columns {
            let (row, column) = n.quotientAndRemainder(dividingBy: columns)
            cells.append(Cell(frame: CGRect(x: 16 + CGFloat(column) * wide + (wide - side) / 2, y: 13 + CGFloat(row) * tall + (tall - side) / 2, width: side, height: side),
                              sign: signs[(n * 7 + row * 11) % signs.count]))
        }
    }

    /// The code of a turn, by cell. Never in the row of the one before, nor one that does not fit.
    func letters(_ turn: Int) -> [Int: String] {
        let fit = codes.filter { $0.count <= columns }
        guard !fit.isEmpty else { return [:] }
        // All of them pass before one comes back: a step that shares no factor with how many there are.
        let step = [17, 19, 23].first { fit.count % $0 != 0 } ?? 1
        let code = fit[(turn % fit.count * step) % fit.count]
        let half = max(1, rows / 2), part = Int(chance(turn, 1) * Double(half))
        let row = rows == 1 ? 0 : turn % 2 == 0 ? part : min(rows - 1, half + Int(chance(turn, 1) * Double(rows - half)))
        let start = row * columns + Int(chance(turn, 2) * Double(columns - code.count + 1))
        return Dictionary(uniqueKeysWithValues: code.enumerated().compactMap { $1 == " " ? nil : (start + $0, String($1)) })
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
        let letters = skin.heading(slab.side * 0.70)
        if let (s, k, f, p) = kept, s == slab, k == scale, f == letters { return p }
        var p = Pictures()
        for cell in slab.cells {
            let sign = Sign(text: cell.sign, side: slab.side)
            if p.carved[cell.sign] == nil {
                p.carved[cell.sign] = picture(Engraved { sign }, slab.side, scale)
                p.lit[cell.sign] = picture(CutThrough(stone: skin.stone!, glow: 6) { sign }, slab.side, scale)
            }
        }
        for letter in Set(codes.joined()).map(String.init) { p.lit[letter] = picture(CutThrough(stone: skin.stone!, glow: 7, depth: 0.35) { Text(letter).font(letters).fixedSize() }, slab.side, scale) }
        kept = (slab, scale, letters, p)
        return p
    }
    private func picture(_ view: some View, _ side: CGFloat, _ scale: CGFloat) -> CGImage? {
        let r = ImageRenderer(content: view.frame(width: side + 2 * Self.margin, height: side + 2 * Self.margin))
        r.scale = scale
        return r.cgImage
    }
}
