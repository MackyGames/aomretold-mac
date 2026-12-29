// Age of Mythology: Retold on the launcher every game shares (macky-core, launcher/LauncherGame.swift): which copies it
// takes, what it can do and how it looks. It looks like the game's own windows because it is made with their pieces,
// read from the player's copy: stone, gold frames, buttons and fonts. The wall behind is the one of the loading
// screen, and cracks as the preparation advances.
import SwiftUI

private func rgb(_ hex: UInt32) -> Color {
    Color(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
}
@MainActor private func half(_ image: NSImage?) -> NSImage? {  // drawn for a screen of two pixels per point
    guard let image, let rep = image.representations.first else { return image }
    image.size = .init(width: rep.pixelsWide / 2, height: rep.pixelsHigh / 2)
    return image
}

/// Without a copy to read them from, the same colors on drawn shapes.
@MainActor private func stone(_ art: GameArt, _ done: Double) -> LauncherSkin {
    let icons: [LauncherSection: String] = [.home: "house.fill", .copy: "folder.fill", .settings: "gearshape.fill"]
    let gold = [rgb(0xFFE9AE), rgb(0xD9A441)]
    return LauncherSkin(
        title: "Age of Mythology: Retold", logo: art["logo"],
        backdrop: art["wall\(min(80, Int(done * 5) * 20))"],
        backdropTint: art.isEmpty ? [rgb(0x3A3530), rgb(0x1C1916)] : [.clear, .black.opacity(0.2)],
        frame: [rgb(0x2C3032), rgb(0x141618)], glow: rgb(0xFFC67A).opacity(0.6), outline: rgb(0x08090A),
        bevelLight: rgb(0xC9B48A).opacity(0.5), bevelDark: .black.opacity(0.6), corner: 4, bulge: 0,
        strip: rgb(0x101213), card: .black.opacity(0.38), screen: .black.opacity(0.38), cardCorner: 3,
        ink: rgb(0xF4F1EA), buttonInk: rgb(0xF9E7B8),
        heading: { art.font("heading", $0) ?? .custom("Cochin-Bold", fixedSize: $0) },
        text: { art.font("text", $0) ?? .system(size: $0) },
        button: [rgb(0x45413C), rgb(0x1C1713)], buttonOn: [rgb(0xFFF1C4), rgb(0xE8B04A)], buttonOnEdge: rgb(0xFFD98A),
        focus: .white, on: [rgb(0xFFD27A), rgb(0xD98E2B)], off: rgb(0x16130F),
        play: [rgb(0xFFF1C4), rgb(0xE3B65C)], playGlyph: rgb(0x20160A), danger: rgb(0xFF9C84),
        icon: { section, _ in icons[section].map { .symbol($0) } },
        pieces: SkinPieces(
            stone: half(art["stone"]), corners: SkinPiece(art["corners"], left: 61, top: 61, scale: 0.34),
            edgeAcross: art["edge_across"], edgeDown: art["edge_down"], frameWidth: 10.9,
            button: SkinPiece(art["button"], left: 40), buttonFocus: SkinPiece(art["button_focus"], left: 56, outset: 16), buttonOff: SkinPiece(art["button_off"], left: 40),
            buttonMain: SkinPiece(art["button_main"], left: 90, outset: 18),
            option: SkinPiece(art["option"], left: 14, top: 14, scale: 0.4), optionOn: SkinPiece(art["option_on"], left: 14, top: 14, scale: 0.4),
            disc: art["disc"], barFrame: SkinPiece(art["bar_frame"], left: 30, top: 30, outset: 18, scale: 0.34), barFill: art["bar_fill"],
            flourishLeft: art["flourish_left"], flourishRight: art["flourish_right"]),
        titleInk: gold, centersTitles: true, rim: rgb(0x9A7636), markInk: rgb(0x20160A), gloss: 0.12, knob: gold, tracking: 0.3)
}

@main @MainActor struct Main {
    static func main() {
        GameLauncher(
            title: "Age of Mythology: Retold", prefix: "aom", helper: "aom_launcher_helper", folder: "Age of Mythology Retold",
            sources: [(.steam, true), (.xbox, false)],
            editions: [.steam: "Age of Mythology: Retold"], steamApp: 1934680, steamGigabytes: 37,
            settings: [.surround],
            saves: { $0 + "/profile/Users/macky/Games/Age of Mythology Retold" },
            skin: stone,
            picture: { art, skin, done in AnyView(GamePicture(skin: skin, art: art, name: "hero", done: done)) },
            thinking: { art, skin, _, symbol in AnyView(SymbolPicture(skin: skin, picture: art["hero"], symbol: symbol)) }
        ).run()
    }
}
