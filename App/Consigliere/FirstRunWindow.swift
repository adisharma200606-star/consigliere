import AppKit
import ApplicationServices
import Combine
import ConsigliereCore
import SwiftUI

/// A short setup, shown once, on a genuinely new install only: which browser pages open in, which language he
/// listens for, and the keys. Then it hands over to the three tutorial slides, in the same look.
///
/// "Genuinely new" means `~/.consigliere/config.json` did not exist when the app started (and the tutorial was
/// never seen, by this name or the old one). Every Mac that has run Consigliere before has that file, so it
/// never shows there. It has to be asked before the Brain exists, because loading the config creates the file:
/// AppDelegate asks `isNewInstall()` first and keeps the answer.
///
/// The choices go through `Brain.update`, the same path the settings window saves through, so they land in
/// config.json and take effect at once. Every choice it offers is also in Settings, and closing it with the red
/// button keeps the defaults (the Mac's own browser and language), which are good ones.
@MainActor
final class FirstRunWindow {
    private var window: NSWindow?
    private var closeWatch: NSObjectProtocol?
    private let tutorial = TutorialWindow()

    /// True only when this launch is the very first on this Mac. Call it before the Brain is made.
    static func isNewInstall() -> Bool {
        return !JSONFile.exists(ConsiglierePaths.configFile) && !TutorialWindow.hasBeenSeen
    }

    /// Shows the setup page. "next" saves the choices, then the slides follow.
    func show(brain: Brain) {
        let start = brain.config
        let theme = NotchTheme(start.theme)
        let view = FirstRunView(theme: theme, hotkeys: start.hotkeys, browser: start.browser, language: start.speechLocale) { [weak self, weak brain] browser, language in
            guard let self = self, let brain = brain else { return }
            // Read the config again rather than reuse `start`: anything changed in Settings meanwhile is kept.
            var config = brain.config
            config.browser = browser
            config.speechLocale = language.trimmingCharacters(in: .whitespaces)
            if config != brain.config { brain.update(config) }
            self.window?.close()
            self.window = nil
            self.tutorial.show(hotkeys: config.hotkeys, theme: NotchTheme(config.theme))
        }
        window?.close()
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.backgroundColor = NSColor(red: 0.012, green: 0.016, blue: 0.024, alpha: 1)
        window.setContentSize(NSSize(width: 560, height: 440))
        window.isReleasedWhenClosed = false
        window.center()
        self.window = window
        // Closed with the red button, let the window go, so nothing in it (the Accessibility light) keeps running.
        if let old = closeWatch { NotificationCenter.default.removeObserver(old) }
        let closing = ObjectIdentifier(window)
        closeWatch = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            // Only this window: `show` may already have put a new one in its place.
            Task { @MainActor in
                if let self = self, let current = self.window, ObjectIdentifier(current) == closing { self.window = nil }
            }
        }
        // No Dock icon, so the app has to step forward by itself for the window to take the keyboard.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// A browser that can be picked: "" is the Mac's default. Search and Brave are offered only when installed,
    /// so nobody picks a browser they do not have.
    struct BrowserChoice: Hashable {
        let id: String
        let name: String
    }

    static func browserChoices() -> [BrowserChoice] {
        var choices = [BrowserChoice(id: "", name: "the mac's default")]
        for (id, name) in [(Config.searchBrowser, "search"), (Config.braveBrowser, "brave")]
        where NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil {
            choices.append(BrowserChoice(id: id, name: name))
        }
        return choices
    }
}

private struct FirstRunView: View {
    let theme: NotchTheme
    let hotkeys: Hotkeys
    @State var browser: String
    @State var language: String
    let done: (String, String) -> Void

    @State private var trusted = AXIsProcessTrusted()
    private let choices = FirstRunWindow.browserChoices()
    private let macLanguage = Config.languageTag(Locale.current.identifier)

    init(theme: NotchTheme, hotkeys: Hotkeys, browser: String, language: String, done: @escaping (String, String) -> Void) {
        self.theme = theme
        self.hotkeys = hotkeys
        _browser = State(initialValue: browser)
        _language = State(initialValue: language)
        self.done = done
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("setup")
                .font(theme.mono(10))
                .kerning(1)
                .foregroundStyle(NotchTheme.faint)
                .padding(.top, 40)

            Text("Before we start.".liner)
                .font(theme.font(46, .thin))
                .kerning(-1.5)
                .foregroundStyle(NotchTheme.text)
                .padding(.top, 8)
                .padding(.bottom, 24)

            VStack(alignment: .leading, spacing: 0) {
                Rectangle().fill(NotchTheme.hairline).frame(height: 1)
                row("web pages") {
                    HStack(spacing: 6) {
                        ForEach(choices, id: \.self) { choice in
                            Button(choice.name) { browser = choice.id }
                                .buttonStyle(ChoiceStyle(theme: theme, chosen: browser == choice.id))
                        }
                    }
                }
                row("talking") {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField(macLanguage, text: $language)
                            .textFieldStyle(.plain)
                            .font(theme.mono(12))
                            .frame(width: 120)
                            .padding(.vertical, 4)
                            .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.18)).frame(height: 1) }
                        caption("empty: this mac's language (\(macLanguage)). or en-in, en-gb, hi-in.")
                    }
                }
                row(keysLabel) {
                    VStack(alignment: .leading, spacing: 6) {
                        caption(keysText)
                        if hotkeys.gestures && !trusted {
                            HStack(spacing: 10) {
                                caption("the taps need accessibility.")
                                Button("allow…") { AccessibilityPermission.openSettings() }
                                    .buttonStyle(PillButtonStyle(theme: theme))
                            }
                        }
                    }
                }
            }

            Spacer()

            HStack {
                caption("all of this is in settings too.")
                Spacer()
                Button("next") { done(browser, language) }
                    .buttonStyle(PillButtonStyle(theme: theme))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.bottom, 30)
        }
        .padding(.horizontal, 44)
        .frame(width: 560, height: 440, alignment: .topLeading)
        .background(
            ZStack {
                Color(red: 0.012, green: 0.016, blue: 0.024)
                LinearGradient(colors: [.clear, theme.accent.opacity(0.08), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .rotationEffect(.degrees(-8))
                    .scaleEffect(1.4)
                if let grain = NotchTheme.grainImage {
                    Image(nsImage: grain).resizable(resizingMode: .tile).opacity(theme.grain)
                }
            }
        )
        .foregroundStyle(NotchTheme.text)
        // The Accessibility switch is flipped in System Settings, so look again every two seconds until it is on.
        .watchingAccessibility($trusted, restartOn: 0)
    }

    private var keysLabel: String {
        return hotkeys.gestures ? "⌘ ⌘" : TutorialWindow.symbols(hotkeys.openBox)
    }

    private var keysText: String {
        let open = TutorialWindow.symbols(hotkeys.openBox)
        if hotkeys.gestures {
            return "tap command twice to open the box. control twice keeps the page in front. hold right option to talk. \(open) also opens it, always."
        }
        return "opens the box. hold \(TutorialWindow.symbols(hotkeys.talk)) to talk."
    }

    private func caption(_ text: String) -> some View {
        Text(text.liner)
            .font(theme.font(13, .light))
            .foregroundStyle(Color(white: 0.7))
            .fixedSize(horizontal: false, vertical: true)
    }

    /// One row in the tutorial's style: a small accent label on the left, the control on the right.
    private func row<Content: View>(_ key: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(key.liner)
                .font(theme.mono(11))
                .foregroundStyle(theme.accent)
                .frame(width: 110, alignment: .leading)
            content()
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(NotchTheme.hairline).frame(height: 1) }
    }
}

/// A choice among a few: the chosen one in the accent colour, the others in the usual hairline outline.
private struct ChoiceStyle: ButtonStyle {
    let theme: NotchTheme
    let chosen: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(theme.mono(11))
            .kerning(0.6)
            .foregroundStyle(chosen ? theme.accent : NotchTheme.text)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .overlay(
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .stroke(chosen ? theme.accent : Color.white.opacity(0.18), lineWidth: 1)
            )
            .contentShape(Rectangle())
    }
}
