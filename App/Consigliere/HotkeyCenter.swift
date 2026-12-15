import AppKit
import ApplicationServices
import ConsigliereCore
import HotKey

/// Turns "ctrl+opt+space" from the config into a registered global hotkey.
///
/// Registration uses the old Carbon hotkey system (through the HotKey library), which needs no special
/// permission and reports both key-down and key-up. Its one limit: a hotkey must contain a normal key,
/// so a modifier alone (just "right option") cannot be used.
@MainActor
final class HotkeyCenter {
    private var registered = [HotKey]()

    /// Returns false when the text could not be understood, so the caller can say so.
    @discardableResult
    func register(_ text: String, onDown: @escaping () -> Void, onUp: (() -> Void)? = nil) -> Bool {
        guard let combo = HotkeyCenter.parse(text) else { return false }
        let hotKey = HotKey(keyCombo: combo)
        hotKey.keyDownHandler = onDown
        hotKey.keyUpHandler = onUp
        registered.append(hotKey)
        return true
    }

    func removeAll() {
        registered.removeAll()
    }

    /// "cmd+shift+k", "opt+space", "ctrl+opt+s". The last piece is the key; the others are modifiers.
    static func parse(_ text: String) -> KeyCombo? {
        let pieces = text.lowercased().split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let keyName = pieces.last, !keyName.isEmpty, let key = Key(string: keyName) else { return nil }
        var modifiers: NSEvent.ModifierFlags = []
        for piece in pieces.dropLast() {
            switch piece {
            case "cmd", "command": modifiers.insert(.command)
            case "opt", "option", "alt": modifiers.insert(.option)
            case "ctrl", "control": modifiers.insert(.control)
            case "shift": modifiers.insert(.shift)
            default: return nil
            }
        }
        return KeyCombo(key: key, modifiers: modifiers)
    }

    /// The config text for a key press, for the "press the keys" recorder in settings: ⌃⌥S becomes "ctrl+opt+s".
    /// Nil when the press cannot be a hotkey (no modifier held, or a key this does not know how to write down).
    static func text(for event: NSEvent) -> String? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var parts: [String] = []
        if flags.contains(.control) { parts.append("ctrl") }
        if flags.contains(.option) { parts.append("opt") }
        if flags.contains(.shift) { parts.append("shift") }
        if flags.contains(.command) { parts.append("cmd") }
        guard !parts.isEmpty else { return nil }

        let functionKeys: [UInt16: String] = [122: "f1", 120: "f2", 99: "f3", 118: "f4", 96: "f5", 97: "f6",
                                              98: "f7", 100: "f8", 101: "f9", 109: "f10", 103: "f11", 111: "f12"]
        var name = ""
        if event.keyCode == 49 {
            name = "space"
        } else if let f = functionKeys[event.keyCode] {
            name = f
        } else if let typed = event.charactersIgnoringModifiers?.lowercased(), typed.count == 1,
                  let ch = typed.first, ch.isASCII, ch.isLetter || ch.isNumber {
            name = typed
        }
        guard !name.isEmpty else { return nil }
        let text = (parts + [name]).joined(separator: "+")
        // Only hand back something the app can really register.
        return parse(text) == nil ? nil : text
    }
}

// MARK: - Key gestures: double-tap and hold

/// Double-tap Command, double-tap Control, hold right Option: shortcuts with nothing to type out or get wrong.
///
/// The box used to open on double-tap Option, but the Claude app uses that same gesture, and both fired at once
/// (Adi, 6 December 2026). Command was free.
///
/// It listens only for modifier keys going down and up (which type nothing), plus the bare fact that some other
/// key or mouse button was pressed, so that Option+E for an accent is never mistaken for a tap. What the other
/// key was is never looked at. `TapDetector` in ConsigliereCore does the deciding and is tested there.
@MainActor
final class KeyGestures {
    var onDoubleCommand: () -> Void = {}
    var onDoubleControl: () -> Void = {}
    var onDoubleShift: () -> Void = {}
    var onHoldStart: () -> Void = {}
    var onHoldEnd: () -> Void = {}
    var onHoldCancel: () -> Void = {}

    private var detector = TapDetector()
    private var monitors: [Any] = []
    private var holdTimer: Timer?
    private var permissionWatch: Timer?

    func apply(on: Bool) {
        stop()
        permissionWatch?.invalidate()
        permissionWatch = nil
        guard on else { return }
        // Why this watch: macOS decides once, when a global listener is set up, whether it may hear other apps'
        // keys. Set up before Accessibility is allowed, it stays deaf for good, even after he allows it, so the
        // taps did nothing until Consigliere was restarted (8 December 2026). Until the permission is there, look
        // every two seconds; the moment it is, set the listeners up again so they can hear.
        let trusted = AXIsProcessTrusted()
        KeyGestures.writeLog(trusted ? "listening (Accessibility allowed)" : "waiting for Accessibility; listeners will restart when it is allowed")
        if !trusted {
            permissionWatch = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self = self, AXIsProcessTrusted() else { return }
                    self.permissionWatch?.invalidate()
                    self.permissionWatch = nil
                    self.apply(on: true)
                }
            }
        }
        let others: NSEvent.EventTypeMask = [.keyDown, .leftMouseDown, .rightMouseDown]
        // Global monitors see other apps; local ones see our own windows (the box, settings). Both are needed.
        let globalFlags = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let keyCode = event.keyCode
            let flags = event.modifierFlags
            let time = event.timestamp
            Task { @MainActor in self?.flagsChanged(keyCode: keyCode, flags: flags, time: time) }
        }
        let globalOthers = NSEvent.addGlobalMonitorForEvents(matching: others) { [weak self] _ in
            Task { @MainActor in if let self = self { self.handle(self.detector.other()) } }
        }
        let localFlags = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let keyCode = event.keyCode
            let flags = event.modifierFlags
            let time = event.timestamp
            Task { @MainActor in self?.flagsChanged(keyCode: keyCode, flags: flags, time: time) }
            return event
        }
        let localOthers = NSEvent.addLocalMonitorForEvents(matching: others) { [weak self] event in
            Task { @MainActor in if let self = self { self.handle(self.detector.other()) } }
            return event
        }
        monitors = [globalFlags, globalOthers, localFlags, localOthers].compactMap { $0 }
    }

    /// Written to ~/.consigliere/debug.log once per launch, so "the taps do nothing" has an answer.
    private static var reportedMissingPermission = false
    static func noteMissingPermission() {
        guard !reportedMissingPermission else { return }
        reportedMissingPermission = true
        NSLog("Consigliere: tap shortcuts are off until Accessibility is allowed (System Settings → Privacy & Security → Accessibility)")
    }

    /// One line per change in ~/.consigliere/keys.log, so "the taps do nothing" has an answer. Never a key.
    static func writeLog(_ text: String) {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".consigliere/keys.log")
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(text)\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private func stop() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        holdTimer?.invalidate()
        holdTimer = nil
        if detector.holding { onHoldEnd() }
        detector = TapDetector()
    }

    /// A modifier key went down or up. The key code says which key; the flags say whether it is now down.
    private func flagsChanged(keyCode: UInt16, flags: NSEvent.ModifierFlags, time: TimeInterval) {
        let key: ModifierKey
        let side: KeySide
        let flag: NSEvent.ModifierFlags
        switch keyCode {
        case 58: key = .option; side = .left; flag = .option
        case 61: key = .option; side = .right; flag = .option
        case 59: key = .control; side = .left; flag = .control
        case 62: key = .control; side = .right; flag = .control
        case 55: key = .command; side = .left; flag = .command
        case 54: key = .command; side = .right; flag = .command
        case 56: key = .shift; side = .left; flag = .shift
        case 60: key = .shift; side = .right; flag = .shift
        default:
            // Caps lock, fn: not a tap of anything.
            handle(detector.other())
            return
        }
        let held = flags.intersection([.option, .control, .command, .shift])
        let now = Int(time * 1000)
        if held.contains(flag) {
            // A hold already going and another modifier pressed: that cancels it (Option-Command-Space).
            handle(detector.down(key, side: side, at: now, alone: held == flag))
            if key == .option && side == .right {
                // Look again just after the hold time: if it is still down, alone, talking starts.
                holdTimer?.invalidate()
                let wait = Double(TapDetector.holdAfter + 20) / 1000
                holdTimer = Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in
                    Task { @MainActor in
                        guard let self = self else { return }
                        let later = Int(ProcessInfo.processInfo.systemUptime * 1000)
                        self.handle(self.detector.tick(at: later))
                    }
                }
            }
        } else {
            handle(detector.up(key, at: now))
        }
    }

    private func handle(_ event: TapEvent?) {
        guard let event = event else { return }
        // Without the Accessibility permission macOS hides other apps' key presses from Consigliere, so ⌘C then ⌘V
        // looks exactly like "Command tapped twice" and the notch opened in the middle of Adi's work (6 Dec 2026).
        // Guessing wrong is worse than doing nothing: no permission, no gestures. A hold already started may end.
        if event != .holdEnd && event != .holdCancel && !AXIsProcessTrusted() {
            KeyGestures.noteMissingPermission()
            return
        }
        if case .double(let key) = event { KeyGestures.writeLog("double tap: \(key)") }
        switch event {
        case .double(.command): onDoubleCommand()
        case .double(.control): onDoubleControl()
        case .double(.shift): onDoubleShift()
        case .double: break
        case .holdStart: onHoldStart()
        case .holdEnd: onHoldEnd()
        case .holdCancel: onHoldCancel()
        }
    }
}

// MARK: - Accessibility

/// The tap shortcuts need Accessibility (System Settings → Privacy & Security → Accessibility → Consigliere)
/// to tell a double tap of ⌘ from ⌘C then ⌘V. This opens that page so he can switch it on.
enum AccessibilityPermission {
    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
