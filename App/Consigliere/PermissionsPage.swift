import AppKit
import ApplicationServices
import AVFoundation
import ConsigliereCore
import Speech
import SwiftUI

/// What macOS has to allow, and why, said before macOS asks.
///
/// Why this exists (Adi, 15 December 2026): "the entire permissions prompt currently looks very spammy". The app
/// used to ask for the microphone and speech recognition the moment it launched, before anyone had seen a
/// window, with Accessibility on top. Now nothing is asked at launch. This page explains each permission in one
/// line, and macOS's own prompt only appears when its button is pressed. Everything else (Reminders, Notes,
/// Calendar, Spotify, the browser) is asked by macOS the first time that thing is used, and the page says so.
@MainActor
enum Permissions {
    /// Microphone and speech recognition, which hold-to-talk needs together.
    static var talkAllowed: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    /// Said no before: macOS will not ask again, so the only way is System Settings.
    static var talkRefused: Bool {
        let speech = SFSpeechRecognizer.authorizationStatus()
        let mic = AVCaptureDevice.authorizationStatus(for: .audio)
        return speech == .denied || speech == .restricted || mic == .denied || mic == .restricted
    }

    static var keysAllowed: Bool { AXIsProcessTrusted() }

    /// Speech first, then the microphone: two macOS prompts, one after the other, and only because a button
    /// asking for exactly that was pressed.
    static func askForTalking(then: @escaping @MainActor () -> Void) {
        SFSpeechRecognizer.requestAuthorization { _ in
            AVCaptureDevice.requestAccess(for: .audio) { _ in
                Task { @MainActor in then() }
            }
        }
    }

    /// macOS's own Accessibility prompt. Asking this way also puts Consigliere in the list in System Settings,
    /// so there is a switch to flip (opening the page alone shows a list without it).
    static func askForKeys() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Something the person's setup uses is not allowed yet.
    static func anythingMissing(_ hotkeys: Hotkeys) -> Bool {
        return !talkAllowed || (hotkeys.gestures && !keysAllowed)
    }

    private static let seenKey = "permissions.introSeen"
    static var introSeen: Bool { UserDefaults.standard.bool(forKey: seenKey) }
    static func markIntroSeen() { UserDefaults.standard.set(true, forKey: seenKey) }
}

/// "What he needs." One row per permission, each with its reason and its own button; a tick once allowed.
struct PermissionsView: View {
    let theme: NotchTheme
    let hotkeys: Hotkeys
    /// "next" or "skip": either way the page is done. Nothing here is required to go on.
    let done: () -> Void

    @State private var trusted = Permissions.keysAllowed
    @State private var talk = Permissions.talkAllowed
    @State private var talkRefused = Permissions.talkRefused

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("permissions")
                .font(theme.mono(10))
                .kerning(1)
                .foregroundStyle(NotchTheme.faint)
                .padding(.top, 40)

            Text("What he needs.".liner)
                .font(theme.font(46, .thin))
                .kerning(-1.5)
                .foregroundStyle(NotchTheme.text)
                .padding(.top, 8)
                .padding(.bottom, 10)

            caption("macos will ask you, not him. here's why, before it does. each one is only for the thing it says.")
                .padding(.bottom, 14)

            VStack(alignment: .leading, spacing: 0) {
                Rectangle().fill(NotchTheme.hairline).frame(height: 1)
                if hotkeys.gestures {
                    row("the taps",
                        why: "accessibility. so tapping ⌘ twice opens the box from any app. he only notices that a key went down, never which one.") {
                        if trusted {
                            allowed
                        } else {
                            Button("allow") { Permissions.askForKeys() }
                                .buttonStyle(PillButtonStyle(theme: theme))
                        }
                    }
                }
                row("talking",
                    why: "microphone and speech recognition. so holding \(talkKey) lets you say a name. he listens only while the key is held.") {
                    if talk {
                        allowed
                    } else if talkRefused {
                        Button("settings…") { Permissions.openMicrophoneSettings() }
                            .buttonStyle(PillButtonStyle(theme: theme))
                    } else {
                        Button("allow") {
                            Permissions.askForTalking {
                                talk = Permissions.talkAllowed
                                talkRefused = Permissions.talkRefused
                            }
                        }
                        .buttonStyle(PillButtonStyle(theme: theme))
                    }
                }
                row("later", why: "reminders, notes, calendar, spotify and your browser. macos asks the first time you use each one, never before.") {
                    EmptyView()
                }
            }

            Spacer()

            HStack {
                Button("skip") { done() }
                    .buttonStyle(.plain)
                    .font(theme.mono(11))
                    .foregroundStyle(NotchTheme.faint)
                caption("  you can allow these later too.")
                Spacer()
                Button("next") { done() }
                    .buttonStyle(PillButtonStyle(theme: theme))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.bottom, 30)
        }
        .padding(.horizontal, 44)
        .frame(width: 560, height: Self.height, alignment: .topLeading)
        .background(Color(red: 0.012, green: 0.016, blue: 0.024))
        .foregroundStyle(NotchTheme.text)
        // Accessibility is switched on in System Settings, out of sight, so look again every two seconds.
        .watchingAccessibility($trusted, restartOn: 0)
        // The talking prompts can also be answered in System Settings: look again whenever the app comes back.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            talk = Permissions.talkAllowed
            talkRefused = Permissions.talkRefused
        }
    }

    static let height: CGFloat = 480

    private var talkKey: String {
        hotkeys.gestures ? "right option" : TutorialWindow.symbols(hotkeys.talk)
    }

    private var allowed: some View {
        Text("✓ allowed")
            .font(theme.mono(11))
            .foregroundStyle(theme.accent)
    }

    private func caption(_ text: String) -> some View {
        Text(text.liner)
            .font(theme.font(13, .light))
            .foregroundStyle(Color(white: 0.7))
            .fixedSize(horizontal: false, vertical: true)
    }

    /// A label on the left, the reason in the middle, the button (or the tick) on the right.
    private func row<Trailing: View>(_ key: String, why: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(key.liner)
                .font(theme.mono(11))
                .foregroundStyle(theme.accent)
                .frame(width: 80, alignment: .leading)
            caption(why)
            Spacer(minLength: 8)
            trailing()
                .frame(minWidth: 84, alignment: .trailing)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(NotchTheme.hairline).frame(height: 1) }
    }
}
