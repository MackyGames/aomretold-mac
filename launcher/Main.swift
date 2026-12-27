// Age of Mythology: Retold on the launcher every game shares (macky-core, launcher/LauncherGame.swift): its look and
// the pictures of the player's own copy. The wall is the one of the loading screen, and cracks as the preparation advances.
import SwiftUI

private func rgb(_ hex: UInt32) -> Color {
    Color(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
}

@MainActor private func stone(_ art: [String: NSImage], _ done: Double) -> LauncherSkin {
    let icons: [LauncherSection: String] = [.home: "house.fill", .copy: "folder.fill", .settings: "gearshape.fill"]
    return LauncherSkin(
        title: "Age of Mythology: Retold", logo: art["logo"],
        backdrop: art["wall\(min(80, Int(done * 5) * 20))"],
        backdropTint: art.isEmpty ? [rgb(0x3A3530), rgb(0x1C1916)] : [.black.opacity(0.1), .black.opacity(0.25)],
        frame: [rgb(0x2B2621).opacity(0.86), rgb(0x1A1613).opacity(0.90)], glow: rgb(0xFFC67A).opacity(0.72), outline: rgb(0x0D0B09),
        bevelLight: rgb(0xC9B48A).opacity(0.55), bevelDark: .black.opacity(0.6), corner: 7, bulge: 0,
        strip: rgb(0x14110E), card: rgb(0x14110E).opacity(0.72), screen: rgb(0x14110E), cardCorner: 5,
        ink: rgb(0xF6EEDC), buttonInk: rgb(0x20160A),
        heading: { .custom("Optima-Bold", fixedSize: $0) }, text: { .custom("Optima-Regular", fixedSize: $0) },
        button: [rgb(0xD9CDB2), rgb(0xB3A482)], buttonOn: [rgb(0xFFD58A), rgb(0xF29A35)], buttonOnEdge: rgb(0xFFE3AE),
        focus: .white, on: [rgb(0xFFC466), rgb(0xF08A24)], off: rgb(0x5A5146),
        play: [rgb(0xFFE0A0), rgb(0xF4A03C), rgb(0xA8570F)], playGlyph: rgb(0x20160A), danger: rgb(0x7A1408),
        icon: { section, _ in icons[section].map { .symbol($0) } })
}

@main @MainActor struct Main {
    static func main() {
        GameLauncher(
            title: "Age of Mythology: Retold", bundleIdentifier: "com.mackygames.aomretold", helper: "aom_launcher_helper",
            log: URL(filePath: NSHomeDirectory()).appending(path: "Library/Logs/MackyGames/Age of Mythology Retold.log"),
            saves: { $0 + "/profile/Users/macky/Games/Age of Mythology Retold" },
            skin: stone,
            picture: { art, skin in
                AnyView(PanelPicture(skin: skin) {
                    Color.black.overlay { if let hero = art["hero"] { Image(nsImage: hero).resizable().interpolation(.high).scaledToFill() } }
                }.accessibilityHidden(true))
            }
        ).run()
    }
}
