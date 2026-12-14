import AppKit
import ConsigliereCore

/// What every feature shares: the notch and what it shows, the sounds, the voice and his lines, the current
/// settings, and the list of things the box can open.
///
/// Before December 2026 all of this lived inside `Brain`, next to every feature, which made Brain nearly 2,000
/// lines long. Now each feature (the timer, jobs, music, ...) is its own object and reaches the notch through
/// this one. The Brain still creates everything and is still the only place that knows every part.
@MainActor
final class Stage {
    let model: NotchModel
    let controller: NotchController
    let sounds = SoundPlayer()
    let mouth = Mouth()

    /// The settings as they are right now. Only the Brain changes them (through `saveConfig`).
    var config: Config
    /// Saves new settings and re-applies everything that depends on them. Set by the Brain.
    var saveConfig: (Config) -> Void = { _ in }
    /// Everything the box matches against: his own entries, his commands, then every installed app. Set by the Brain.
    var searchableProvider: () -> [CatalogEntry] = { [] }
    var searchable: [CatalogEntry] { searchableProvider() }

    /// How often each thing was opened (~/.consigliere/usage.json), so the most used come first.
    private(set) var usage: [String: Int]
    private var lineState: LineState
    private let lineBank: LineBank
    private var closeTask: Task<Void, Never>?
    /// When set, a row picked on the chooser screen goes here. Cleared whenever the notch closes.
    var chooserAction: ((Int) -> Void)?
    /// Things to drop when the notch closes (a question being asked, a microphone listening, ...).
    private var closeHooks: [() -> Void] = []

    init(config: Config) {
        self.config = config
        usage = UsageStore.load()
        lineState = LineStateStore.load()
        lineBank = LineBankStore.load(from: Bundle.main.url(forResource: "lines", withExtension: "json"))
        model = NotchModel(theme: NotchTheme(config.theme))
        controller = NotchController(model: model)
    }

    // MARK: - Usage

    func count(_ entryName: String) {
        guard !entryName.isEmpty else { return }
        usage[entryName, default: 0] += 1
        UsageStore.save(usage)
    }

    // MARK: - Lines

    /// Picks a line from the bank and remembers it, so the same one is not said again soon.
    /// `frequency` nil means the dial in the settings.
    func pickLine(_ category: String, target: String? = nil, frequency: Double? = nil) -> LinePick? {
        let pick = Lines.pick(bank: lineBank, state: &lineState, category: category, target: target,
                              frequency: frequency ?? config.theme.voice.frequency, rng: { Double.random(in: 0..<1) })
        LineStateStore.save(lineState)
        return pick
    }

    /// Says a line without showing anything: for answers that happen while some other screen stays up.
    /// `always` ignores the frequency dial, for things he was asked to tell.
    func speak(_ category: String, target: String? = nil, always: Bool = false) {
        if let pick = pickLine(category, target: target, frequency: always ? 1 : nil), config.speak { mouth.say(pick) }
    }

    /// Shows a line in the notch and, some of the time, says it. `text` replaces what is shown (used for
    /// confirmations like "call mom · Tomorrow 17:00") while the voice still says a proper line.
    func showLine(category: String, target: String?, text: String? = nil, alwaysSpeak: Bool = false, hold: Double? = nil) {
        let pick = pickLine(category, target: target, frequency: alwaysSpeak ? 1.0 : nil)

        model.isListening = false
        model.lineText = text ?? pick?.text ?? ""
        model.screen = .line
        if !controller.isOpen { controller.open(takeKeyboard: false) }
        if let pick = pick, config.speak { mouth.say(pick) }

        let shown = model.lineText
        closeAfter(hold ?? (1.3 + Double(shown.count) * 0.045))
    }

    /// The "nope" sound and a line saying what went wrong. `hold` nil: long enough to read it.
    func refuse(_ text: String, hold: Double? = nil) {
        sounds.play(.unknown)
        showLine(category: "unknown", target: nil, text: text, hold: hold)
    }

    // MARK: - Opening and closing

    func closeAfter(_ seconds: Double) {
        cancelAutoClose()
        closeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.close()
        }
    }

    func cancelAutoClose() {
        closeTask?.cancel()
        closeTask = nil
    }

    /// Run `hook` every time the notch closes. Features use it to forget what was pending.
    func onClose(_ hook: @escaping () -> Void) {
        closeHooks.append(hook)
    }

    func close() {
        cancelAutoClose()
        closeHooks.forEach { $0() }
        model.isListening = false
        model.inputHint = nil
        chooserAction = nil
        controller.close()
    }

    /// Shows a "which one?" list. The picked row's number goes to `action`, once.
    func choose(title: String, options: [String], action: @escaping (Int) -> Void) {
        model.chooserTitle = title
        model.chooserOptions = options
        chooserAction = action
        model.screen = .chooser
    }

    /// A row on the chooser screen was picked.
    func chosen(_ index: Int) {
        guard let action = chooserAction else { return }
        chooserAction = nil
        action(index)
    }
}
