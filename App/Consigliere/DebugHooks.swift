#if DEBUG
import AppKit

/// Launch arguments for checking a build by picture, without a screenshot permission. Debug builds only: the
/// copy installed by scripts/install.sh is a Release build and ignores them, so nothing in daily use can trip them.
///
///   `-openMusic YES`               opens the player (it plays nothing)
///   `-wheel YES`                   ... in its click-wheel look
///   `-musicSnapshot /path/name`    also saves name-main.png, then name-playlists.png, name-inside.png, name-later.png
///   `-musicPlayTest YES`           ... and presses the first song, to check playing end to end
///   `-settingsSnapshot /path/name` opens Settings and saves a picture of four pages
@MainActor
enum DebugHooks {
    static func start(model: NotchModel, music: MusicFeature, settingsWindow: SettingsWindow, openSettings: @escaping () -> Void) {
        if let path = UserDefaults.standard.string(forKey: "settingsSnapshot") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { openSettings() }
            for (delay, page) in [(2.5, SettingsPage.general), (3.5, .music), (4.5, .jobs), (5.5, .things)] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak settingsWindow] in
                    settingsWindow?.state?.page = page
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { settingsWindow?.snapshot(to: "\(path)-\(page).png") }
                }
            }
        }
        guard UserDefaults.standard.bool(forKey: "openMusic") else { return }
        let wheel = UserDefaults.standard.bool(forKey: "wheel")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak music] in music?.open(wheel: wheel) }
        guard let path = UserDefaults.standard.string(forKey: "musicSnapshot") else { return }
        let steps: [(Double, String, () -> Void)] = [
            (3, "-main.png", {}),
            (5, "-playlists.png", { [weak model] in
                if wheel { model?.wheel.turn(2); model?.wheel.centre() } else { model?.music.show(.playlists) }
            }),
            (7, "-inside.png", { [weak model] in if wheel { model?.wheel.centre() } else { model?.music.choose(0) } }),
            (11, "-later.png", { [weak model] in
                if UserDefaults.standard.bool(forKey: "musicPlayTest") && !wheel { model?.music.choose(1) }
            })
        ]
        for (delay, suffix, action) in steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                action()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { snapshotNotch(to: path + suffix) }
            }
        }
    }

    /// Saves a picture of the open notch.
    private static func snapshotNotch(to path: String) {
        guard let window = NSApp.windows.first(where: { $0.isVisible && String(describing: type(of: $0)).contains("DynamicNotchPanel") }),
              let view = window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
#endif
