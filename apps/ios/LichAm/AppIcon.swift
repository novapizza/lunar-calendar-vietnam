import UIKit
import LunarCore

/// The home screen icon follows the app's main colour (Màu chủ đạo, or the mệnh's palette), as
/// Android's LauncherIcon: Hỏa is the primary icon (AppIcon), the other palettes alternate icons
/// (AppIcon-Kim … in Assets.xcassets, drawn by scripts/gen-icons.mjs with Android's launcher
/// backgrounds; listed in project.yml).
///
/// iOS changes an icon only while the app is in front, and then shows its own "icon changed" alert:
/// so it is set when the palette changes and when the app becomes active (a mệnh changed by a new
/// birth date, an earlier change that failed), and only when it differs from the one on show.
enum AppIcon {
    static func name(_ palette: MenhElement) -> String? {
        palette == .hoa ? nil : "AppIcon-" + palette.rawValue.capitalized
    }

    @MainActor static func apply(_ palette: MenhElement) {
        let app = UIApplication.shared
        // UI tests change colours and must not meet the system's alert.
        guard app.supportsAlternateIcons, !CommandLine.arguments.contains("-ui-reset") else { return }
        let want = name(palette)
        guard app.alternateIconName != want else { return }
        app.setAlternateIconName(want) { _ in }
    }
}
