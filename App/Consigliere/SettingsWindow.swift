import AppKit
import Speech
import Combine
import ApplicationServices
import UniformTypeIdentifiers
import ConsigliereCore
import SwiftUI

/// The settings window. Opened by typing "settings" in the notch, or from the right-click menu on the notch.
/// Everything here edits the same `config.json` described in docs/GUIDE.md; nothing is stored anywhere else
/// except the API key, which goes to the Keychain.
@MainActor
final class SettingsWindow {
    private var window: NSWindow?
    private(set) var state: SettingsState?

    /// For checking a build: saves a picture of the window.
    func snapshot(to path: String) {
        guard let view = window?.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    func show(brain: Brain, page: SettingsPage? = nil) {
        defer { if let page = page { state?.page = page } }
        if window == nil {
            let state = SettingsState(brain: brain)
            self.state = state
            let host = NSHostingController(rootView: SettingsView(state: state))
            let window = NSWindow(contentViewController: host)
            window.title = "Consigliere"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = NSColor(red: 0.05, green: 0.055, blue: 0.07, alpha: 1)
            window.setContentSize(NSSize(width: 860, height: 600))
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
            // Closed, the window is kept (it reopens where it was), but nothing in it should keep working.
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.state?.isShowing = false }
            }
        }
        state?.isShowing = true
        state?.openings += 1
        // The app has no Dock icon, so it has to step forward by itself for the window to take the keyboard.
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

/// A working copy of the config. Every change is written back through the Brain (which re-applies everything)
/// half a second after the last one, so dragging a slider saves once, not on every step.
@MainActor
final class SettingsState: ObservableObject {
    private var saving: [AnyCancellable] = []
    var accent: Color { NotchTheme(config.theme).accent }

    let brain: Brain
    @Published var config: Config
    @Published var selection: String? = nil
    @Published var apiKey: String = ""
    @Published var anthropicKey: String = ""
    @Published var spotifyID: String = ""
    @Published var spotifySecret: String = ""
    @Published var gnaniKey: String = ""
    @Published var note: String = ""
    @Published var page: SettingsPage = .general
    /// The window is open. Anything that keeps looking (the Accessibility light) stops while it is closed.
    var isShowing = true
    /// Goes up each time the window is opened, so what stopped while it was closed starts again.
    @Published var openings = 0

    init(brain: Brain) {
        self.brain = brain
        self.config = brain.config
        self.apiKey = AskClient.Keychain.read() ?? ""
        self.anthropicKey = AskClient.Keychain.read(account: AskProvider.anthropic.keychainAccount) ?? ""
        self.spotifyID = AskClient.Keychain.read(account: MusicPlayer.clientIDAccount) ?? ""
        self.spotifySecret = AskClient.Keychain.read(account: MusicPlayer.clientSecretAccount) ?? ""
        self.gnaniKey = AskClient.Keychain.read(account: GnaniClient.keyAccount) ?? ""
        saving = [
            $config.dropFirst().debounce(for: .milliseconds(500), scheduler: RunLoop.main)
                .sink { [weak self] config in self?.brain.update(config); self?.saidSaved() },
            $apiKey.dropFirst().debounce(for: .milliseconds(800), scheduler: RunLoop.main)
                .sink { [weak self] key in AskClient.Keychain.write(key.filter { !$0.isWhitespace }); self?.saidSaved() },
            $anthropicKey.dropFirst().debounce(for: .milliseconds(800), scheduler: RunLoop.main)
                .sink { [weak self] key in AskClient.Keychain.write(key.filter { !$0.isWhitespace }, account: AskProvider.anthropic.keychainAccount); self?.saidSaved() },
            // Pasted keys often bring a space or a line break along; Spotify then rejects them.
            $spotifyID.dropFirst().debounce(for: .milliseconds(800), scheduler: RunLoop.main)
                .sink { [weak self] id in AskClient.Keychain.write(id.filter { !$0.isWhitespace }, account: MusicPlayer.clientIDAccount); self?.saidSaved() },
            $spotifySecret.dropFirst().debounce(for: .milliseconds(800), scheduler: RunLoop.main)
                .sink { [weak self] secret in AskClient.Keychain.write(secret.filter { !$0.isWhitespace }, account: MusicPlayer.clientSecretAccount); self?.saidSaved() },
            $gnaniKey.dropFirst().debounce(for: .milliseconds(800), scheduler: RunLoop.main)
                .sink { [weak self] key in AskClient.Keychain.write(key.filter { !$0.isWhitespace }, account: GnaniClient.keyAccount); self?.saidSaved() }
        ]
    }

    private var noteTask: Task<Void, Never>?
    private func saidSaved() {
        note = "saved"
        noteTask?.cancel()
        noteTask = Task { try? await Task.sleep(nanoseconds: 1_500_000_000); if !Task.isCancelled { note = "" } }
    }

    var selectedIndex: Int? {
        guard let selection = selection else { return nil }
        return config.catalog.firstIndex { $0.name == selection }
    }

    func addEntry(from tab: TabGrabber.Tab? = nil) {
        var name = "new thing"
        var n = 2
        while config.catalog.contains(where: { $0.name == name }) {
            name = "new thing \(n)"
            n += 1
        }
        let entry = CatalogEntry(name: name, display: tab?.title.isEmpty == false ? tab?.title : nil, aliases: [], kind: .site,
                                 target: tab?.url ?? "https://", profile: "personal")
        config.catalog.append(entry)
        selection = name
        note = tab == nil ? "" : "Filled in from the page in front. Give it a name."
    }

    /// Opens the usual "choose a file" window on the Applications folder and returns the chosen app.
    static func pickApp() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "Choose an app"
        panel.prompt = "Choose"
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    func addApp() {
        guard let url = SettingsState.pickApp() else { return }
        let app = AppIndex.describe(url)
        var name = app.name.lowercased()
        var n = 2
        while config.catalog.contains(where: { $0.name == name }) {
            name = "\(app.name.lowercased()) \(n)"
            n += 1
        }
        config.catalog.append(CatalogEntry(name: name, display: app.name, aliases: [], kind: .app, target: app.bundleID ?? url.path))
        selection = name
        note = "Added \(app.name). Give it a shorter name or nicknames if you like, then Save."
    }

    func addFrontPage() {
        guard let tab = TabGrabber.frontTab() else {
            note = "No browser page in front, or the browser would not say. Open the page, then try again."
            return
        }
        addEntry(from: tab)
    }

    func deleteSelected() {
        guard let index = selectedIndex else { return }
        config.catalog.remove(at: index)
        selection = nil
    }

    /// A name that another entry already answers to, if any.
    func clash(for entry: CatalogEntry) -> String? {
        let mine = Set(entry.keys.map { TextTools.normalize($0) }.filter { !$0.isEmpty })
        for other in config.catalog where other.name != entry.name {
            for key in other.keys where mine.contains(TextTools.normalize(key)) {
                return "\"\(key)\" already opens \(other.shownName)."
            }
        }
        return nil
    }

}

// MARK: - The window's layout

/// The pages down the side. Everyday things first; what is set once and forgotten lives under Advanced.
enum SettingsPage: String, CaseIterable, Identifiable {
    case general = "General", things = "Things", music = "Music", jobs = "Jobs", voice = "Voice and sound", ask = "Ask", advanced = "Advanced"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .general: return "switch.2"
        case .things: return "square.grid.2x2"
        case .music: return "music.note"
        case .jobs: return "checklist"
        case .voice: return "waveform"
        case .ask: return "sparkles"
        case .advanced: return "slider.horizontal.3"
        }
    }
}

/// Redesigned on 9 December 2026 (Adi: plain, hard to find things in, too many options): a dark window in the
/// notch's colours, pages down the side, the everyday settings first, the rare ones folded away under "More".
/// Changes save themselves a moment after they are made, so there is no Save button to forget.
struct SettingsView: View {
    @ObservedObject var state: SettingsState
    private var page: SettingsPage { state.page }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(Color.white.opacity(0.06)).frame(width: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(page.rawValue).font(.system(size: 24, weight: .bold)).foregroundStyle(NotchTheme.text)
                    content
                }
                .padding(28)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .ignoresSafeArea()
        .background(Color(red: 0.05, green: 0.055, blue: 0.07))
        .preferredColorScheme(.dark)
        .tint(state.accent)
        .frame(minWidth: 820, minHeight: 560)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Consigliere").font(.system(size: 15, weight: .bold)).foregroundStyle(NotchTheme.text)
                    Text(state.note.isEmpty ? "at your service" : state.note).font(.system(size: 11)).foregroundStyle(NotchTheme.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 18)
            ForEach(SettingsPage.allCases) { item in
                let on = item == page
                Button { state.page = item } label: {
                    HStack(spacing: 10) {
                        Image(systemName: item.symbol).frame(width: 18)
                        Text(item.rawValue)
                        Spacer()
                    }
                    .font(.system(size: 13, weight: on ? .semibold : .regular))
                    .foregroundStyle(on ? Color.black : NotchTheme.text.opacity(0.85))
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(RoundedRectangle(cornerRadius: 8).fill(on ? NotchTheme.text : Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Button { state.brain.showTutorial() } label: {
                Label("How it works", systemImage: "questionmark.circle").font(.system(size: 12)).foregroundStyle(NotchTheme.secondary)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 10)
        }
        .padding(.top, 44)
        .padding(.bottom, 20)
        .padding(.horizontal, 10)
        .frame(width: 200)
        .background(Color.white.opacity(0.025))
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .general: GeneralPage(state: state)
        case .things: ThingsPage(state: state)
        case .music: MusicPage(state: state)
        case .jobs: JobsPage(state: state)
        case .voice: VoicePage(state: state)
        case .ask: AskPage(state: state)
        case .advanced: AdvancedPage(state: state)
        }
    }
}

// MARK: - Pieces every page uses

/// A rounded panel with a small heading, holding rows.
private struct Card<Content: View>: View {
    let title: String
    var footnote: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.system(size: 10.5, weight: .semibold)).kerning(1).foregroundStyle(NotchTheme.secondary)
            VStack(alignment: .leading, spacing: 12) { content }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.045)))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white.opacity(0.06)))
            if let footnote = footnote {
                Text(footnote).font(.system(size: 11)).foregroundStyle(NotchTheme.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// One setting: what it is (and a line saying more, if needed) on the left, its control on the right.
private struct Row<Control: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder let control: Control

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13)).foregroundStyle(NotchTheme.text)
                if let detail = detail {
                    Text(detail).font(.system(size: 11)).foregroundStyle(NotchTheme.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control
        }
    }
}

private struct ToggleRow: View {
    let title: String
    var detail: String? = nil
    @Binding var on: Bool
    var body: some View {
        Row(title: title, detail: detail) { Toggle("", isOn: $on).toggleStyle(.switch).labelsHidden() }
    }
}

/// The rarely needed settings of a page, folded away until opened.
private struct More<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.easeOut(duration: 0.15)) { open.toggle() } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).rotationEffect(.degrees(open ? 90 : 0))
                    Text(title).font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(NotchTheme.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                VStack(alignment: .leading, spacing: 12) { content }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.03)))
            }
        }
    }
}

private struct FieldRow: View {
    let title: String
    var detail: String? = nil
    var placeholder = ""
    @Binding var text: String
    var width: CGFloat = 220
    var body: some View {
        Row(title: title, detail: detail) { TextField(placeholder, text: $text).textFieldStyle(.roundedBorder).frame(width: width) }
    }
}

/// A language to choose from a list, instead of a code to type. Choosing saves it straight away (the whole
/// window saves as you go), and "✓ Saved" shows beside it for a moment so that is plain.
/// A value that is not in the list (typed by hand into config.json) is kept and shown as itself.
private struct LanguageRow: View {
    let title: String
    var detail: String? = nil
    let choices: [LanguageChoice]
    @Binding var code: String
    @State private var justSaved = false
    @State private var savedTask: Task<Void, Never>?

    private var shown: [LanguageChoice] {
        choices.contains { $0.code == code } ? choices : choices + [LanguageChoice(code, code)]
    }

    var body: some View {
        Row(title: title, detail: detail) {
            HStack(spacing: 8) {
                if justSaved {
                    Text("✓ Saved").font(.system(size: 11, weight: .semibold)).foregroundStyle(.green)
                }
                Picker("", selection: $code) {
                    ForEach(shown, id: \.code) { choice in Text(choice.label).tag(choice.code) }
                }
                .labelsHidden().frame(width: 260)
            }
        }
        .onChange(of: code) { _ in
            justSaved = true
            savedTask?.cancel()
            savedTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                if !Task.isCancelled { justSaved = false }
            }
        }
    }
}

/// One language in a list: the code kept in the config, and what the list shows.
struct LanguageChoice: Hashable {
    let code: String
    let label: String
    init(_ code: String, _ label: String) { self.code = code; self.label = label }
}


/// What Gnani's Prisma v3.0 hears (docs.gnani.ai, Supported Languages). Up to four can be given together, and
/// "indic-auto" lets it work out which one is spoken. English letters come back for en-IN, the language's own
/// script for the others, which the box then cannot match to names: English (India) is the one for opening things.
let gnaniLanguages: [LanguageChoice] = [
    LanguageChoice("", "This Mac's language"),
    LanguageChoice("en-IN", "English and Hinglish (India), English letters"),
    LanguageChoice("hi-IN,en-IN", "Hindi and English, Hindi in Hindi letters"),
    LanguageChoice("indic-auto", "Any Indian language, Gnani guesses"),
    LanguageChoice("hi-IN", "Hindi"),
    LanguageChoice("bn-IN", "Bengali"),
    LanguageChoice("gu-IN", "Gujarati"),
    LanguageChoice("kn-IN", "Kannada"),
    LanguageChoice("ml-IN", "Malayalam"),
    LanguageChoice("mr-IN", "Marathi"),
    LanguageChoice("pa-IN", "Punjabi"),
    LanguageChoice("ta-IN", "Tamil"),
    LanguageChoice("te-IN", "Telugu")
]

/// Every language Apple's speech recognition knows on this Mac, by name, "This Mac's language" first.
let appleSpeechLanguages: [LanguageChoice] = {
    let here = Locale.current
    let all = SFSpeechRecognizer.supportedLocales().map { locale -> LanguageChoice in
        let code = locale.identifier.replacingOccurrences(of: "_", with: "-")
        return LanguageChoice(code, here.localizedString(forIdentifier: locale.identifier) ?? code)
    }
    return [LanguageChoice("", "This Mac’s language")] + all.sorted { $0.label.localizedCompare($1.label) == .orderedAscending }
}()

/// Who he is: the dragon, the folder already in the config, and every picture uploaded before, as thumbnails to
/// click; plus "Upload a picture…", which makes a new one with `CharacterMaker` and switches to it.
private struct CharacterPicker: View {
    @ObservedObject var state: SettingsState
    @State private var made: [URL] = CharacterMaker.madeBefore()
    @State private var pixelLook = false
    @State private var working = false
    @State private var problem: String?

    /// A choice: its folder as kept in the config ("" is the dragon) and a picture of it.
    private struct Choice: Identifiable {
        let folder: String
        let label: String
        let picture: NSImage?
        var id: String { folder }
    }

    private var choices: [Choice] {
        var list = [Choice(folder: "", label: "the dragon", picture: CharacterFrames.bundled.idle.first)]
        let uploaded = made.map { CharacterPicker.tilded($0.path) }
        let current = state.config.character.folder
        // His own folder (his own character art, or drawn frames), if it is not one of the uploaded ones.
        if !current.isEmpty, !uploaded.contains(current) {
            let frames = CharacterFrames.load(folder: current)
            if frames.idle.first !== CharacterFrames.bundled.idle.first {
                list.append(Choice(folder: current, label: (current as NSString).lastPathComponent, picture: frames.idle.first))
            }
        }
        for (url, folder) in zip(made, uploaded) {
            list.append(Choice(folder: folder, label: url.lastPathComponent, picture: CharacterFrames.load(folder: folder).idle.first))
        }
        return list
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(choices) { choice in
                        let chosen = isChosen(choice.folder)
                        Button { choose(choice.folder) } label: {
                            Group {
                                if let picture = choice.picture {
                                    Image(nsImage: picture).resizable().interpolation(.none).scaledToFit()
                                } else {
                                    Image(systemName: "questionmark")
                                }
                            }
                            .frame(width: 44, height: 44)
                            .padding(4)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(chosen ? 0.1 : 0.03)))
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(chosen ? state.accent : Color.white.opacity(0.08), lineWidth: chosen ? 2 : 1))
                        }
                        .buttonStyle(.plain)
                        .help(choice.label)
                        .contextMenu {
                            if let url = made.first(where: { CharacterPicker.tilded($0.path) == choice.folder }) {
                                Button("Delete \(choice.label)") { delete(url) }
                            }
                        }
                    }
                }
                .padding(2)
            }
            HStack(spacing: 12) {
                Button(working ? "Making him…" : "Upload a picture…") { upload() }
                    .disabled(working)
                Toggle("Pixel look", isOn: $pixelLook).toggleStyle(.checkbox)
                    .help("Small and blocky, like the dragon. Off keeps the picture smooth.")
                Spacer()
            }
            if let problem = problem {
                Text(problem).font(.system(size: 11)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func isChosen(_ folder: String) -> Bool {
        let current = state.config.character.folder
        if folder.isEmpty { return CharacterFrames.load(folder: current).idle.first === CharacterFrames.bundled.idle.first }
        return current == folder
    }

    private func choose(_ folder: String) {
        state.config.character.folder = folder
        // Uploaded pictures are made facing the way they were; only drawn sprite sets may face left.
        if made.contains(where: { CharacterPicker.tilded($0.path) == folder }) || folder.isEmpty {
            state.config.character.facesLeft = false
        }
    }

    private func upload() {
        let panel = NSOpenPanel()
        panel.title = "Choose a picture"
        panel.prompt = "Use this"
        panel.allowedContentTypes = CharacterMaker.pictureTypes
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let file = panel.url else { return }
        working = true
        problem = nil
        Task { @MainActor in
            defer { working = false }
            do {
                let folder = try await CharacterMaker.make(from: file, pixelLook: pixelLook)
                made = CharacterMaker.madeBefore()
                choose(CharacterPicker.tilded(folder.path))
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private func delete(_ url: URL) {
        let folder = CharacterPicker.tilded(url.path)
        CharacterMaker.remove(url)
        made = CharacterMaker.madeBefore()
        if state.config.character.folder == folder { choose("") }
    }

    /// "/Users/adi/.consigliere/x" as "~/.consigliere/x", the way the config keeps paths.
    static func tilded(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }
}

/// A switch and a clock for a time kept in the config as "HH:MM", where "" means off.
/// A real time picker, so nobody has to know the "HH:MM" format or wonder whether 9:5 works.
private struct TimeRow: View {
    let title: String
    var detail: String? = nil
    @Binding var time: String
    /// The time the clock shows when it is switched on from off.
    var offTime = "09:00"

    var body: some View {
        Row(title: title, detail: detail) {
            HStack(spacing: 10) {
                if !time.isEmpty {
                    DatePicker("", selection: clock, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.stepperField)
                }
                Toggle("", isOn: Binding(get: { !time.isEmpty }, set: { time = $0 ? offTime : "" }))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
        }
    }

    /// "HH:MM" as a Date today, and back. Only the hour and minute matter.
    private var clock: Binding<Date> {
        Binding(
            get: {
                let parts = time.split(separator: ":").compactMap { Int($0) }
                let hour = parts.first ?? 9, minute = parts.count > 1 ? parts[1] : 0
                return Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
            }
        )
    }
}

private struct NumberRow: View {
    let title: String
    var detail: String? = nil
    @Binding var value: Double
    var body: some View {
        Row(title: title, detail: detail) { TextField("", value: $value, format: .number).textFieldStyle(.roundedBorder).frame(width: 90) }
    }
}

private struct IntRow: View {
    let title: String
    var detail: String? = nil
    @Binding var value: Int
    var body: some View {
        Row(title: title, detail: detail) { TextField("", value: $value, format: .number).textFieldStyle(.roundedBorder).frame(width: 90) }
    }
}

// MARK: - General

private struct GeneralPage: View {
    @ObservedObject var state: SettingsState
    @State private var trusted = AXIsProcessTrusted()

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Card(title: "Shortcuts") {
                ToggleRow(title: "Tap shortcuts", on: $state.config.hotkeys.gestures)
                if state.config.hotkeys.gestures {
                    HStack(spacing: 8) {
                        Circle().fill(trusted ? Color.green : Color.orange).frame(width: 8, height: 8)
                        Text(trusted ? "Listening." : "Off until Accessibility is allowed (without it, ⌘C then ⌘V would look like a double tap).")
                            .font(.system(size: 12)).foregroundStyle(trusted ? NotchTheme.secondary : Color.orange)
                        Spacer()
                        if !trusted { Button("Allow…") { AccessibilityPermission.openSettings() } }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        shortcut("⌘ ⌘", "open the box")
                        shortcut("⇧ ⇧", "open the music player")
                        shortcut("⌃ ⌃", "save the page in front")
                        shortcut("hold right ⌥", "talk; let go when done")
                        shortcut(TutorialWindow.symbols(state.config.hotkeys.openBox), "also opens the box, always (no permission needed)")
                    }
                }
            }
            Card(title: "Everyday") {
                ToggleRow(title: "He speaks", detail: "A short line in his voice after you do something.", on: $state.config.speak)
                ToggleRow(title: "Interface sounds", on: $state.config.feedback.sounds)
                Row(title: "Open web pages in") {
                    Picker("", selection: $state.config.browser) {
                        Text("The Mac's default").tag("")
                        Text("Search").tag(Config.searchBrowser)
                        Text("Brave").tag(Config.braveBrowser)
                    }
                    .labelsHidden().frame(width: 160)
                }
                ToggleRow(title: "Every app on this Mac opens by name", on: $state.config.includeInstalledApps)
            }
            Card(title: "Talking", footnote: "With Gnani on, what you say while holding the talk key is also sent to Gnani (api.vachana.ai) when you let go, with the names of your things as hints. Apple's words are used if Gnani has no key, is slow or fails. The key stays in this Mac's Keychain.") {
                ToggleRow(title: "Hear me with Gnani", detail: "Better with Indian English, Hindi and the two mixed.", on: $state.config.gnani.on)
                if state.config.gnani.on {
                    Row(title: "Gnani API key", detail: "From app.gnani.ai/voice") {
                        SecureField("", text: $state.gnaniKey).textFieldStyle(.roundedBorder).frame(width: 260)
                    }
                    LanguageRow(title: "Language", detail: "For opening things by voice, pick English and Hinglish: the box matches names in English letters.",
                                choices: gnaniLanguages, code: $state.config.gnani.language)
                }
            }
        }
        .watchingAccessibility($trusted, restartOn: state.openings) { [weak state] in state?.isShowing ?? false }
    }

    private func shortcut(_ keys: String, _ what: String) -> some View {
        HStack(spacing: 12) {
            Text(keys).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(NotchTheme.text)
                .padding(.horizontal, 8).frame(minWidth: 110, alignment: .leading).frame(height: 24)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.07)))
            Text(what).font(.system(size: 12)).foregroundStyle(NotchTheme.secondary)
        }
    }
}

// MARK: - Things

private struct ThingsPage: View {
    @ObservedObject var state: SettingsState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Everything the box opens by name. Pick one to change it.").font(.system(size: 12)).foregroundStyle(NotchTheme.secondary)
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    List(state.config.catalog, id: \.name, selection: $state.selection) { entry in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.shownName)
                            Text(entry.keys.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.045)))
                    .frame(height: 360)
                    HStack {
                        Menu("Add") {
                            Button("The page I'm on") { state.addFrontPage() }
                            Button("A web page") { state.addEntry() }
                            Button("An app…") { state.addApp() }
                        }
                        .frame(width: 80)
                        Spacer()
                        Button("Delete") { state.deleteSelected() }.disabled(state.selectedIndex == nil)
                    }
                }
                .frame(width: 250)

                if let index = state.selectedIndex {
                    EntryForm(entry: $state.config.catalog[index], selection: $state.selection, clash: state.clash(for: state.config.catalog[index]))
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.045)))
                } else {
                    Text("Pick a thing on the left, or add one.")
                        .foregroundStyle(NotchTheme.secondary)
                        .frame(maxWidth: .infinity, minHeight: 200)
                }
            }
        }
    }
}

// MARK: - Music

private struct MusicPage: View {
    @ObservedObject var state: SettingsState

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if state.config.music.player == "spotify" {
                SpotifyConnectCard(state: state)
            }
            Card(title: "Player") {
                Row(title: "Music plays in") {
                    Picker("", selection: $state.config.music.player) {
                        Text("Spotify").tag("spotify")
                        Text("Apple Music").tag("music")
                    }
                    .labelsHidden().frame(width: 160)
                }
                if state.config.music.player == "spotify" {
                    Row(title: "\"music\" and ⇧ ⇧ open", detail: "Typing \"ipod\" always opens the click-wheel player.") {
                        Picker("", selection: $state.config.music.look) {
                            Text("The player").tag("panel")
                            Text("The click wheel").tag("wheel")
                        }
                        .labelsHidden().frame(width: 160)
                    }
                    ToggleRow(title: "Show what's playing beside the notch", detail: "A tiny cover and moving bars while music plays. Click to open the player.",
                              on: $state.config.music.showBesideNotch)
                    ToggleRow(title: "Lyrics in the player", detail: "Finds the words on LRCLIB, a free lyrics site. Only the song's name, artist, album and length are sent.",
                              on: $state.config.music.lyrics)
                    ToggleRow(title: "Start Spotify hidden with Consigliere", detail: "So playing never waits for Spotify to start. Costs some memory.",
                              on: $state.config.music.startSpotifyHidden)
                }
            }
            if state.config.music.player == "spotify" {
                More(title: "Spotify, advanced") {
                    Row(title: "Client secret", detail: "Not needed. Only lets \"play …\" search Spotify while you are logged out.") {
                        SecureField("", text: $state.spotifySecret).textFieldStyle(.roundedBorder).frame(width: 300)
                    }
                }
            }
        }
    }
}

// MARK: - Jobs

private struct JobsPage: View {
    @ObservedObject var state: SettingsState
    /// The folders as typed, kept apart so a comma being typed is not tidied away mid-word.
    @State private var foldersText: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Card(title: "The list", footnote: "Type \"work: email the landlord\" to put a job in a folder. Right-click a job to move it.") {
                FieldRow(title: "Folders", detail: "Separated by commas. Empty: one plain list.", text: $foldersText, width: 260)
                    .onAppear { foldersText = state.config.jobs.groups.joined(separator: ", ") }
                    .onChange(of: foldersText) { text in
                        state.config.jobs.groups = JobsConfig.cleanGroups(text.split(separator: ",").map(String.init))
                    }
                TimeRow(title: "The list opens by itself", detail: "Once a day, quietly, so the day can be planned. It never takes the keyboard.",
                        time: $state.config.jobs.openListAt, offTime: "10:00")
                ToggleRow(title: "Ask helps sort new jobs", detail: "Only when the plain rules can't tell what a job opens or which folder it goes in. Sends the job's title and the names of your things and folders to the company Ask uses, with your key.",
                          on: $state.config.jobs.smart)
            }
            SyncCard(state: state)
            More(title: "His timing") {
                FieldRow(title: "He comes out from", detail: "HH:MM", text: $state.config.jobs.dayStart, width: 90)
                FieldRow(title: "Bedtime", detail: "HH:MM; before 04:00 means after midnight", text: $state.config.jobs.bedtime, width: 90)
                IntRow(title: "Minutes between visits", value: $state.config.jobs.cooldownMinutes)
                IntRow(title: "Minutes \"later\" waits", value: $state.config.jobs.laterMinutes)
                Row(title: "How bold he gets when ignored") {
                    Stepper("\(state.config.jobs.maxLevel)", value: $state.config.jobs.maxLevel, in: 0...3)
                }
                ToggleRow(title: "He may fly out of the notch", on: $state.config.character.roam)
            }
        }
    }
}

/// Settings → Jobs → Sync: Reminders (both ways), a calendar and Notes (one way). The work is JobsSyncFeature's.
private struct SyncCard: View {
    @ObservedObject var state: SettingsState
    /// The calendars jobs can go in. Nil until Calendar access is allowed.
    @State private var calendars: [String]? = JobsSyncFeature.writableCalendars()

    var body: some View {
        Card(title: "Sync", footnote: "Everything stays between this Mac and Apple's own apps; iCloud carries it to your iPhone. A Google calendar added in System Settings → Internet Accounts can be picked too. macOS asks once before Consigliere may use Reminders, Calendar or Notes.") {
            ToggleRow(title: "Keep jobs in Reminders", detail: "Both ways: tick, rename or add a job (due today) on your phone and it changes here.",
                      on: $state.config.jobs.sync.reminders)
            if state.config.jobs.sync.reminders {
                FieldRow(title: "List", detail: "Made in Reminders if it isn't there.", placeholder: JobsSyncConfig.defaultList,
                         text: $state.config.jobs.sync.remindersList, width: 180)
            }
            Row(title: "Put timed jobs in a calendar", detail: "One way: a job with a time becomes an event at that time.") {
                if let calendars = calendars {
                    Picker("", selection: $state.config.jobs.sync.calendar) {
                        Text("Off").tag("")
                        // The one chosen before stays listed even if it is missing now, so the picker never goes blank.
                        if !state.config.jobs.sync.calendar.isEmpty && !calendars.contains(state.config.jobs.sync.calendar) {
                            Text(state.config.jobs.sync.calendar).tag(state.config.jobs.sync.calendar)
                        }
                        ForEach(calendars, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden().frame(width: 180)
                } else {
                    Button("Allow Calendar…") { JobsSyncFeature.askForCalendars { calendars = $0 } }
                }
            }
            ToggleRow(title: "Write the day's jobs to Notes", detail: "One way: a note per day, \"Jobs · Tuesday 15 December\", as a checklist.",
                      on: $state.config.jobs.sync.notes)
        }
    }
}

// MARK: - Voice and sound

private struct VoicePage: View {
    @ObservedObject var state: SettingsState

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Card(title: "His voice", footnote: "More Italian voices: System Settings → Accessibility → Spoken Content → System Voice → Manage Voices → Italian.") {
                ToggleRow(title: "He speaks", on: $state.config.speak)
                Row(title: "Voice") {
                    Picker("", selection: $state.config.theme.voice.voiceName) {
                        Text("Best Italian voice installed").tag("")
                        ForEach(Mouth.italianVoiceNames, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden().frame(width: 220)
                }
                Row(title: "How often he talks") { Slider(value: $state.config.theme.voice.frequency, in: 0...1).frame(width: 220) }
                Row(title: "Speed") { Slider(value: $state.config.theme.voice.rate, in: 0.6...1.4).frame(width: 220) }
                Row(title: "Pitch") { Slider(value: $state.config.theme.voice.pitch, in: 0.5...1.5).frame(width: 220) }
                HStack { Spacer(); Button("Say a line") { state.brain.sayTestLine(with: state.config.theme.voice) } }
            }
            Card(title: "Sounds") {
                ToggleRow(title: "Interface sounds", on: $state.config.feedback.sounds)
                Row(title: "Volume") { Slider(value: $state.config.feedback.volume, in: 0...1).frame(width: 220) }
                ToggleRow(title: "Trackpad taps", on: $state.config.feedback.haptics)
            }
        }
    }
}

// MARK: - Ask

private struct AskPage: View {
    @ObservedObject var state: SettingsState
    private var provider: AskProvider { state.config.ask.askProvider }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Card(title: "Who answers", footnote: "Bring your own key: questions go straight from this Mac to the company you choose, and you pay them directly (both are paid; see their pricing). The key stays in this Mac's Keychain.") {
                Row(title: "Provider") {
                    Picker("", selection: $state.config.ask.provider) {
                        ForEach(AskProvider.allCases, id: \.rawValue) { Text($0.displayName).tag($0.rawValue) }
                    }
                    .labelsHidden().pickerStyle(.segmented).frame(width: 220)
                }
                if provider == .anthropic {
                    Row(title: "API key", detail: "From console.anthropic.com/settings/keys") {
                        SecureField("", text: $state.anthropicKey).textFieldStyle(.roundedBorder).frame(width: 260)
                    }
                    FieldRow(title: "Model", detail: "Empty: \(provider.defaultModel). Others: claude-sonnet-5-5, claude-haiku-5-5", placeholder: provider.defaultModel, text: $state.config.ask.model)
                } else {
                    Row(title: "API key", detail: "From ollama.com/settings/keys") {
                        SecureField("", text: $state.apiKey).textFieldStyle(.roundedBorder).frame(width: 260)
                    }
                    FieldRow(title: "Model", detail: "Empty: \(provider.defaultModel). Others at ollama.com/search?c=cloud", placeholder: provider.defaultModel, text: $state.config.ask.model)
                }
                if !state.config.ask.model.isEmpty && !provider.owns(model: state.config.ask.model) {
                    Text("\"\(state.config.ask.model)\" isn't one of \(provider.displayName)'s, so \(provider.defaultModel) answers.")
                        .font(.system(size: 12)).foregroundStyle(NotchTheme.secondary)
                }
            }
            More(title: "Effort, prices and budget") {
                FieldRow(title: "Effort", detail: "For thinking models: low, medium or high. Empty leaves it out.", text: $state.config.ask.effort, width: 120)
                NumberRow(title: "Price per million tokens read (USD)", value: $state.config.ask.inputUSDPerMillionTokens)
                NumberRow(title: "Price per million tokens written (USD)", value: $state.config.ask.outputUSDPerMillionTokens)
                NumberRow(title: "Monthly budget (USD)", detail: "0: no limit. Prices at 0 count Anthropic's list price; Ollama's monthly plans are not counted.", value: $state.config.ask.monthlyBudgetUSD)
                Text(String(format: "Spent this month: $%.4f", AskClient.Spending.thisMonth())).font(.system(size: 12)).foregroundStyle(NotchTheme.secondary)
            }
        }
    }
}

// MARK: - Advanced

private struct AdvancedPage: View {
    @ObservedObject var state: SettingsState

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Card(title: "Hotkeys", footnote: "These work as well as the taps. Click one and press the keys you want (hold ⌃, ⌥, ⇧ or ⌘ and press a letter, a number or space). Escape cancels.") {
                HotkeyField(title: "Open the box", text: $state.config.hotkeys.openBox)
                HotkeyField(title: "Hold to talk", text: $state.config.hotkeys.talk)
                HotkeyField(title: "Save the page in front", text: $state.config.hotkeys.saveTab)
                HotkeyField(title: "Mark my place", text: $state.config.hotkeys.markPlace)
            }
            Card(title: "Character", footnote: "Upload any picture: a sticker, a drawing, a photo of your dog. A background is cut out on this Mac, nothing is sent anywhere, and the picture is made to bob and wobble like him. Right-click one you made to delete it. Drawn frames work too: a folder with an animated idle.gif, or idle_0.png, idle_1.png… and fly_0.png….") {
                CharacterPicker(state: state)
                NumberRow(title: "Size in points", value: $state.config.character.size)
                ToggleRow(title: "The pictures face left", on: $state.config.character.facesLeft)
                FieldRow(title: "Character folder", text: $state.config.character.folder, width: 260)
            }
            Card(title: "Mac") {
                LanguageRow(title: "Language for talking", detail: "What Apple listens for when you hold the talk key.",
                            choices: appleSpeechLanguages, code: $state.config.speechLocale)
                if state.config.usesBrave {
                    FieldRow(title: "Brave personal profile folder", text: $state.config.brave.personalProfileDir)
                    FieldRow(title: "Brave work profile folder", text: $state.config.brave.workProfileDir)
                }
                HStack {
                    Spacer()
                    Button("Show the config file in Finder") { NSWorkspace.shared.activateFileViewerSelecting([ConsiglierePaths.configFile]) }
                }
            }
        }
    }
}

private struct EntryForm: View {
    @Binding var entry: CatalogEntry
    @Binding var selection: String?
    let clash: String?

    private var aliasText: Binding<String> {
        Binding(
            get: { entry.aliases.joined(separator: ", ") },
            set: { entry.aliases = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
        )
    }

    private func optional(_ keyPath: WritableKeyPath<CatalogEntry, String?>) -> Binding<String> {
        Binding(
            get: { entry[keyPath: keyPath] ?? "" },
            set: { entry[keyPath: keyPath] = $0.isEmpty ? nil : $0 }
        )
    }

    var body: some View {
        Form {
            TextField("Name (what you type)", text: Binding(
                get: { entry.name },
                set: { entry.name = $0.lowercased(); selection = entry.name }
            ))
            TextField("Other names, separated by commas", text: aliasText)
            TextField("Shown as", text: optional(\.display))

            Picker("Opens", selection: $entry.kind) {
                Text("A web page").tag(EntryKind.site)
                Text("An app").tag(EntryKind.app)
                Text("A folder or file").tag(EntryKind.path)
                Text("Something built in").tag(EntryKind.tool)
            }

            if entry.kind == .app {
                HStack {
                    if let icon = appIcon {
                        Image(nsImage: icon).resizable().frame(width: 28, height: 28)
                    }
                    Text(appSummary).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    Button("Choose app…") { chooseApp() }
                }
            } else {
                TextField(targetLabel, text: $entry.target)
            }

            if entry.kind == .site {
                Picker("Brave profile (only when links open in Brave)", selection: Binding(get: { entry.profile ?? "personal" }, set: { entry.profile = $0 })) {
                    Text("Personal").tag("personal")
                    Text("Work").tag("work")
                }
                TextField("Search address, with {q} where the words go (optional)", text: optional(\.searchTemplate))
                Toggle("Remember where I left off", isOn: $entry.living)
            }

            if let clash = clash {
                Text(clash).foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    /// The app this entry opens, if it can be found.
    private var appURL: URL? {
        if entry.target.hasSuffix(".app") { return URL(fileURLWithPath: ConsiglierePaths.expandTilde(entry.target)) }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: entry.target) ?? Opener.findApp(named: entry.name)
    }

    private var appIcon: NSImage? {
        guard let url = appURL else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    private var appSummary: String {
        guard let url = appURL else { return entry.target.isEmpty ? "No app chosen" : "Not found on this Mac" }
        return AppIndex.describe(url).name
    }

    private func chooseApp() {
        guard let url = SettingsState.pickApp() else { return }
        let app = AppIndex.describe(url)
        entry.target = app.bundleID ?? url.path
        if entry.display == nil || entry.display?.isEmpty == true { entry.display = app.name }
        if entry.name.hasPrefix("new thing") {
            entry.name = app.name.lowercased()
            selection = entry.name
        }
    }

    private var targetLabel: String {
        switch entry.kind {
        case .site: return "Address"
        case .app: return "Bundle identifier, like com.valvesoftware.steam"
        case .path: return "Path, like ~/Downloads"
        case .tool: return "Tool name: timer, note, reminder, pull, help or settings"
        }
    }
}


/// One hotkey, set by pressing it. Nothing is typed out, so nothing can be misspelled.
@MainActor
private struct HotkeyField: View {
    let title: String
    @Binding var text: String
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack {
            Text(title).font(.system(size: 13)).foregroundStyle(NotchTheme.text)
            Spacer()
            Button(recording ? "press the keys…" : TutorialWindow.symbols(text)) {
                if recording { stopRecording() } else { startRecording() }
            }
            .frame(minWidth: 130)
        }
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        recording = true
        // While recording, key presses in this window come here instead of being typed anywhere.
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {            // escape: leave it as it was
                stopRecording()
            } else if let combo = HotkeyCenter.text(for: event) {
                text = combo
                stopRecording()
            }
            return nil
        }
    }

    private func stopRecording() {
        if let monitor = monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }
}


// MARK: Spotify login

/// Connecting Spotify, step by step, in plain words (Adi, 15 December 2026: "make the user journey as seamless as
/// possible ... EASY and simple written and it should be visible").
///
/// Why every person needs their own free Spotify developer app: since February 2026 Spotify lets one app's key
/// serve only five people, and lifting that limit is only for companies. A key shipped inside Consigliere would
/// work for five people and fail for everyone else. So the card says so ("Spotify's rules, sorry. Not mine!"),
/// and makes the two minutes painless: a button straight to Spotify's "create app" page, exactly what to type
/// into each box with a copy button, a field for the Client ID, and Connect. Connected, it folds to one line.
private struct SpotifyConnectCard: View {
    @ObservedObject var state: SettingsState
    @State private var loggedIn = SpotifyAuth.shared.isLoggedIn
    @State private var status: String?
    @State private var working = false
    @State private var copied: String?

    /// Spotify's Dashboard (it asks you to log in to Spotify first if needed); "Create app" is on it.
    private static let createAppURL = URL(string: "https://developer.spotify.com/dashboard")!

    /// A Client ID is 32 letters and digits. Anything else was probably copied wrongly (often the secret).
    private var idLooksRight: Bool {
        let id = state.spotifyID.filter { !$0.isWhitespace }
        return id.count == 32 && id.allSatisfy { $0.isLetter || $0.isNumber }
    }

    var body: some View {
        if loggedIn {
            Card(title: "Spotify") {
                HStack {
                    Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.system(size: 13, weight: .medium))
                    Text("Play anything by name, and your playlists, covers and lyrics in the notch.")
                        .font(.system(size: 11)).foregroundStyle(NotchTheme.secondary)
                    Spacer()
                    Button("Log out") {
                        SpotifyAuth.shared.logOut()
                        SpotifyLibrary.shared.forget()
                        loggedIn = false
                    }
                }
            }
        } else {
            Card(title: "Connect Spotify",
                 footnote: "Without this, play, pause and skip still work. Your Spotify password never passes through Consigliere; the key stays in this Mac's Keychain.") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Spotify makes every app use its own key, so you need one too.")
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(NotchTheme.text)
                    Text("Spotify's rules, sorry. Not mine! It's free, takes about two minutes, and you only do it once. (Spotify asks for a Premium account.)")
                        .font(.system(size: 12)).foregroundStyle(NotchTheme.secondary).fixedSize(horizontal: false, vertical: true)
                }

                step(1, "Open Spotify's page, log in, and click Create app.") {
                    Button("Open Spotify") { NSWorkspace.shared.open(Self.createAppURL) }
                }

                step(2, "Fill in the boxes like this, tick the two terms boxes, and press Save.") {
                    EmptyView()
                }
                VStack(alignment: .leading, spacing: 6) {
                    copyLine("App name", "Consigliere")
                    copyLine("App description", "My Mac")
                    copyLine("Redirect URI", SpotifyAuth.redirectURI, note: "press Add after pasting")
                }
                .padding(.leading, 30)

                step(3, "On your new app's page, copy the Client ID and paste it here.") {
                    TextField("Client ID", text: $state.spotifyID)
                        .textFieldStyle(.roundedBorder).frame(width: 260)
                }
                if !state.spotifyID.isEmpty && !idLooksRight {
                    Text("That doesn't look like a Client ID (32 letters and numbers). Make sure it's the Client ID, not the secret.")
                        .font(.system(size: 11)).foregroundStyle(.orange).padding(.leading, 30)
                }

                step(4, "Connect. Spotify opens in your browser; say yes.") {
                    Button(working ? "Waiting for Spotify…" : "Connect") { connect() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!idLooksRight || working)
                }
                if let status = status {
                    Text(status).font(.system(size: 12)).foregroundStyle(.orange).padding(.leading, 30)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func connect() {
        // Saved now, not after the usual short wait, because the login reads the ID from the Keychain at once.
        AskClient.Keychain.write(state.spotifyID.filter { !$0.isWhitespace }, account: MusicPlayer.clientIDAccount)
        working = true
        status = nil
        SpotifyAuth.shared.logIn { problem in
            working = false
            status = problem
            loggedIn = SpotifyAuth.shared.isLoggedIn
            if problem == nil { SpotifyLibrary.shared.refresh() }
        }
    }

    /// "1  Open Spotify's page…   [button]"
    private func step<Control: View>(_ number: Int, _ text: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Text("\(number)")
                .font(.system(size: 12, weight: .bold)).foregroundStyle(.black)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.white.opacity(0.85)))
            Text(text).font(.system(size: 13)).foregroundStyle(NotchTheme.text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            control()
        }
    }

    /// "Redirect URI   http://127.0.0.1:8973/callback   [Copy]"
    private func copyLine(_ label: String, _ value: String, note: String? = nil) -> some View {
        HStack(spacing: 10) {
            Text(label).font(.system(size: 11)).foregroundStyle(NotchTheme.secondary).frame(width: 110, alignment: .leading)
            Text(value).font(.system(size: 12, design: .monospaced)).foregroundStyle(NotchTheme.text).textSelection(.enabled)
            Button(copied == value ? "Copied" : "Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(value, forType: .string)
                copied = value
            }
            .controlSize(.small)
            if let note = note {
                Text(note).font(.system(size: 11)).foregroundStyle(NotchTheme.secondary)
            }
        }
    }
}

// MARK: - The Accessibility light

/// Keeps a "may the tap shortcuts hear the keys?" light up to date, here and on the first-run page.
///
/// Why not a timer every two seconds, as until December 2026: that one ran for as long as the window existed,
/// closed or not, and kept asking long after the answer was yes (and once allowed, it stays allowed). Now it asks
/// every two seconds only while the answer is still no and `keepLooking` says the window is open, once more each
/// time the window opens (`restartOn` changes), and whenever Consigliere comes to the front, in case
/// Accessibility was switched off in System Settings meanwhile.
private struct AccessibilityWatch<Token: Equatable>: ViewModifier {
    @Binding var trusted: Bool
    let restartOn: Token
    let keepLooking: @MainActor () -> Bool

    func body(content: Content) -> some View {
        content
            .task(id: restartOn) {
                trusted = AXIsProcessTrusted()
                while !trusted, keepLooking(), !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    trusted = AXIsProcessTrusted()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                trusted = AXIsProcessTrusted()
            }
    }
}

extension View {
    func watchingAccessibility<Token: Equatable>(_ trusted: Binding<Bool>, restartOn token: Token,
                                                 keepLooking: @escaping @MainActor () -> Bool = { true }) -> some View {
        modifier(AccessibilityWatch(trusted: trusted, restartOn: token, keepLooking: keepLooking))
    }
}
