// Age of Mythology: Retold on the launcher every game shares (macky-core, launcher/LauncherGame.swift): which copies it
// takes, what it can do and how it looks. The whole window is the rock of the loading screen, carved (LauncherStone.swift):
// while the game is prepared the rock cracks, and when it is ready the game is behind it. Of the player's copy it only
// takes the logo, the picture and the fonts.
import SwiftUI

private func rgb(_ hex: UInt32) -> Color {
    Color(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
}

@MainActor private func stone(_ art: GameArt, _ done: Double) -> LauncherSkin {
    let icons: [LauncherSection: String] = [.home: "house.fill", .copy: "folder.fill", .settings: "gearshape.fill"]
    let gold = [rgb(0xFFF3CF), rgb(0xF5C468)], ink = rgb(0xF6F1E6), dark = rgb(0x0C0A08)
    return LauncherSkin(
        title: "Age of Mythology: Retold", logo: art["logo"], backdrop: nil, backdropTint: [.clear],
        frame: [rgb(0x4A443D), rgb(0x3A352F)], glow: rgb(0xFFC67A).opacity(0.5), outline: dark,
        bevelLight: .white.opacity(0.2), bevelDark: .black.opacity(0.5), corner: 5, bulge: 4,  // on stone, room for the worn edges
        strip: rgb(0x2A2622), card: rgb(0x2A2622), screen: rgb(0x2A2622), cardCorner: 4,
        ink: ink, buttonInk: ink,
        heading: { art.font("heading", $0) ?? .custom("Cochin-Bold", fixedSize: $0) },
        text: { art.font("text", $0) ?? .system(size: $0) },
        button: [rgb(0x5A534A), rgb(0x4A443D)], buttonOn: gold, buttonOnEdge: gold[0],
        focus: .white, on: gold, off: dark, play: gold, playGlyph: dark, danger: rgb(0xFFB3A0),
        icon: { section, _ in icons[section].map { .symbol($0) } },
        stone: StoneLook(light: [rgb(0xFFF3CF), rgb(0xF2B552)]),
        titleInk: gold, centersTitles: true, markInk: rgb(0x20160A), tracking: 0.3)
}

private let titleOfArt = 0.125  // the top of the picture is the game's title, which the launcher already shows

/// The game behind the rock: the wall cracks as the preparation advances, and opens when it is ready.
private struct Behind: View {
    let skin: LauncherSkin, art: GameArt, done: Double
    var body: some View {
        if done >= 1, art["hero"] != nil { GamePicture(skin: skin, art: art, name: "hero", without: titleOfArt) }
        else if let wall = art["wall\(min(80, Int(done * 5) * 20))"] {
            PanelPicture(skin: skin) {
                GeometryReader { g in  // the wall breaks above its middle: that point goes to the middle of the opening
                    let tall = max(g.size.height, g.size.width * wall.size.height / wall.size.width), wide = tall * wall.size.width / wall.size.height
                    Image(nsImage: wall).resizable().interpolation(.high).frame(width: wide, height: tall)
                        .offset(x: (g.size.width - wide) / 2, y: min(0, max(g.size.height - tall, g.size.height / 2 - tall * 0.42)))
                }
            }
            .accessibilityHidden(true)
        } else { PanelPicture(skin: skin) { Carved(.wall) }.accessibilityHidden(true) }
    }
}

@main @MainActor struct Main {
    static func main() {
        GameLauncher(
            title: "Age of Mythology: Retold", prefix: "aom", helper: "aom_launcher_helper", folder: "Age of Mythology Retold",
            sources: [(.steam, true), (.xbox, false)],
            editions: [.steam: "Age of Mythology: Retold"], steamApp: 1934680, steamGigabytes: 37,
            settings: [.fullscreen, .surround, .share],
            saves: { $0 + "/profile/Users/macky/Games/Age of Mythology Retold" },
            skin: stone,
            picture: { art, skin, done in AnyView(Behind(skin: skin, art: art, done: done)) },
            thinking: { art, skin, _, symbol in AnyView(SymbolPicture(skin: skin, picture: art["hero"], symbol: symbol, without: titleOfArt)) }
        ).run()
    }
}
