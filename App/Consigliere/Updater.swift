import AppKit
import Sparkle

/// Keeps Consigliere up to date for people who downloaded it from GitHub Releases rather than building it.
///
/// Sparkle does the real work: once a day it reads `appcast.xml` (a small list saying "the newest version is
/// 1.3, here is its zip"), and if that is newer than this copy it shows a window offering to install it.
/// Before swapping anything in, it checks the zip's EdDSA signature against the public key in Info.plist
/// (`SUPublicEDKey`). Only someone holding the private key, kept in GitHub's secrets, can make a zip that
/// passes, so a hijacked download cannot slip in a different app.
///
/// This class is deliberately thin: it starts Sparkle and gives the menu one thing to call.
/// How releases are made and signed is in docs/RELEASING.md.
final class Updater: NSObject, SPUStandardUserDriverDelegate {
    /// Nil when Sparkle is switched off (see `hasRealKey`). Everything below then quietly does nothing.
    private var controller: SPUStandardUpdaterController?

    override init() {
        super.init()
        // Without a real public key Sparkle cannot check any signature. Starting it anyway would greet the
        // person with an error window, so until the one-time setup is done the updater simply stays off.
        guard Updater.hasRealKey else {
            NSLog("Consigliere: updates are off (no SUPublicEDKey yet, see docs/RELEASING.md)")
            return
        }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
    }

    /// True when the menu item should be offered at all.
    var isAvailable: Bool { controller != nil }

    /// "Check for Updates…": always shows an answer, even "you're up to date".
    func checkForUpdates() {
        guard let controller = controller else { return }
        // Consigliere has no Dock icon, so it is never the front app on its own. Without this, Sparkle's
        // window would open behind whatever is in front and look as if nothing happened.
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    /// The public key in Info.plist, if it is a real one: base64 that decodes to the 32 bytes of an Ed25519 key.
    /// The placeholder from project.yml ("REPLACE_WITH_…") fails this, which is the point.
    private static var hasRealKey: Bool {
        guard let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String,
              let bytes = Data(base64Encoded: key) else { return false }
        return bytes.count == 32
    }

    // MARK: SPUStandardUserDriverDelegate

    /// An app with no Dock icon should not have a window pushed in front of the person's work.
    /// Saying yes here makes Sparkle's once-a-day "an update is ready" window appear without stealing focus;
    /// it waits behind until looked at. (Sparkle also logs a warning for menu bar apps that do not say this.)
    var supportsGentleScheduledUpdateReminders: Bool { true }
}
