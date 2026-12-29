// Age of Mythology: Retold on the launcher every game shares (macky-core, launcher/LauncherGame.swift): which copies it
// takes, what it can do and how it looks. The whole window is the rock of the loading screen, carved (LauncherStone.swift).
// While the game is translated so are some hieroglyphs (Inscription.swift); home shows the expansions. Of the player's copy
// it only takes the fonts; the logo is ours to carry (resources/logo.png), so it is there before the copy is found.
import SwiftUI

private func rgb(_ hex: UInt32) -> Color {
    Color(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
}

@MainActor private let logo = Bundle.main.image(forResource: "logo")

@MainActor private func stone(_ art: GameArt, _ done: Double) -> LauncherSkin {
    let icons: [LauncherSection: String] = [.home: "house.fill", .copy: "folder.fill", .settings: "gearshape.fill"]
    let gold = [rgb(0xFFF3CF), rgb(0xF5C468)], ink = rgb(0xF6F1E6), dark = rgb(0x0C0A08)
    return LauncherSkin(
        title: "Age of Mythology: Retold", logo: logo, backdrop: nil, backdropTint: [.clear],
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

@main @MainActor struct Main {
    static func main() {
        GameLauncher(
            title: "Age of Mythology: Retold", prefix: "aom", helper: "aom_launcher_helper", folder: "Age of Mythology Retold",
            sources: [(.steam, true), (.xbox, false)],
            editions: [.steam: "Age of Mythology: Retold"], steamApp: 1934680, steamGigabytes: 37,
            packs: [.init(id: "2991170", name: "Immortal Pillars", group: "expansions"), .init(id: "2991180", name: "Heavenly Spear", group: "expansions"),
                    .init(id: "4197940", name: "Obsidian Mirror", group: "expansions"),
                    .init(id: "2991190", name: "New Gods Pack: Freyr", group: "gods"), .init(id: "3398380", name: "New Gods Pack: Demeter", group: "gods")],
            packsAtHome: true,
            settings: [.fullscreen, .surround, .share, .reports],
            saves: { $0 + "/profile/Users/macky/Games/Age of Mythology Retold" },
            skin: stone,
            picture: { _, skin, done in AnyView(Inscription(skin: skin, done: done)) },
            packIcon: { _, pack, _ in AnyView(Emblem(pack: pack.id)) }
        ).run()
    }
}
