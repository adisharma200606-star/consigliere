import AppKit
import SwiftUI
import ConsigliereCore

/// The entry point. There is no main window: the app lives in the notch and is driven by hotkeys.
/// Everything interesting is set up by `AppDelegate`, which owns the `Brain`.
@main
struct ConsigliereApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // A scene is required. Settings has its own window, opened by SettingsWindow, so this one stays empty.
        Settings {
            EmptyView()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var brain: Brain?
    private var firstRun: FirstRunWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSUIElement already hides the Dock icon; this makes sure of it when run from Xcode.
        NSApp.setActivationPolicy(.accessory)
        NotchTheme.registerFonts()
        // Before the brain loads anything: carry the files over from when the app was called Brochacho.
        for line in ConsiglierePaths.moveOldFolders() { NSLog("Consigliere: \(line)") }
        // Also before the brain: the saved keys and small settings, from the app's old identifier to its new one.
        IdentityMigration.runOnce()
        // Asked before the brain exists, because loading the config creates config.json. On a new install the
        // tutorial is marked seen here so the brain does not show it as well: the setup page shows it next.
        let newInstall = FirstRunWindow.isNewInstall()
        if newInstall { TutorialWindow.markSeen() }
        let brain = Brain()
        brain.start()
        self.brain = brain
        if newInstall {
            let firstRun = FirstRunWindow()
            self.firstRun = firstRun
            // A moment after launch, so the notch is in place before the window appears.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak brain] in
                guard let brain = brain else { return }
                firstRun.show(brain: brain)
            }
        } else if FirstRunWindow.needsPermissionsPage(brain.config) {
            // Already set up, but something it uses is not allowed (after an update, or the new identity):
            // explain, once, instead of letting macOS prompt out of nowhere.
            let firstRun = FirstRunWindow()
            self.firstRun = firstRun
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak brain] in
                guard let brain = brain else { return }
                firstRun.showPermissionsOnly(brain: brain)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        brain?.shutDown()
    }
}
