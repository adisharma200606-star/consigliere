import AppKit
import Combine
import ConsigliereCore
import SwiftUI

/// The Brain connects everything. It is the only class that knows about all the others.
///
///   hotkeys, the notch sensor  ->  Brain  ->  ConsigliereCore decides  ->  Brain acts  ->  notch, voice, sounds
///
/// Two rules shape almost every method here:
///   1. The action happens first. The line, the sound and the voice come after and never hold it up.
///   2. He never speaks first. Everything below starts from something the person did.
@MainActor
final class Brain {
    /// The notch, sounds, voice, lines and settings every feature shares.
    private let stage: Stage
    private let timer: TimerFeature
    private let capture: CaptureFeature
    private let music: MusicFeature
    private let character: CharacterFeature
    private let jobs: JobsFeature
    var config: Config { stage.config }

    /// Every installed app, as catalog entries. Filled in shortly after launch.
    private var installedApps: [CatalogEntry] = []

    // The parts.
    private var model: NotchModel { stage.model }
    private var controller: NotchController { stage.controller }
    private var sounds: SoundPlayer { stage.sounds }
    private var mouth: Mouth { stage.mouth }
    private let sensor = NotchSensor()
    private let hotkeys = HotkeyCenter()
    private let ears = Ears()
    private let settingsWindow = SettingsWindow()
    private let tutorialWindow = TutorialWindow()
    private let gestures = KeyGestures()
    /// Sparkle, for copies downloaded from GitHub Releases. Off until the signing key is set up.
    private let updater = Updater()

    // What is going on right now.
    private var decision: Decision?
    /// Counts each hold-to-talk, so a late answer from Gnani for an earlier one is ignored.
    private var talkSerial = 0
    private var askTask: Task<Void, Never>?

    init() {
        let loaded = ConfigStore.load()
        var config = loaded.config
        if let problem = loaded.problem { NSLog("Consigliere: config problem, using defaults for now: \(problem)") }


        // Bring an existing config up to date with any built-in command added since it was first written
        // (config.json otherwise keeps whatever catalog it had on day one, forever — see CatalogMigration).
        let migrationState = CatalogMigrationStore.load()
        let migrated = CatalogMigration.merge(existing: config.catalog, defaults: DefaultCatalog.entries,
                                              alreadyOffered: Set(migrationState.offered))
        if migrated.catalog != config.catalog || migrated.offered != migrationState.offered.sorted() {
            // A local copy: a closure may not touch `self` (and so `config`) until init has set every property.
            let before = Set(config.catalog.map(\.name))
            let added = migrated.catalog.map(\.name).filter { !before.contains($0) }
            config.catalog = migrated.catalog
            CatalogMigrationStore.save(CatalogMigrationState(offered: migrated.offered))
            do {
                try ConfigStore.save(config)
                NSLog("Consigliere: added built-in commands to config.json: \(added)")
            } catch {
                NSLog("Consigliere: could not save config.json after adding built-ins: \(error)")
            }
        }

        // One time only: switch "He may fly out of the notch" back off. A version from 24 October 2026 turned it
        // on by default for a few hours, and a config saved then kept it on. Adi never wanted it on: he wants him
        // sitting by the notch when a job is due. After this runs once, the switch is his again.
        let roamResetKey = "consigliere.roamReset.2026-11"
        if !UserDefaults.standard.bool(forKey: roamResetKey) {
            UserDefaults.standard.set(true, forKey: roamResetKey)
            if config.character.roam {
                config.character.roam = false
                try? ConfigStore.save(config)
                NSLog("Consigliere: switched the fly-out setting back off (one time)")
            }
        }

        stage = Stage(config: config)
        timer = TimerFeature(stage: stage)
        capture = CaptureFeature(stage: stage)
        music = MusicFeature(stage: stage)
        character = CharacterFeature(stage: stage)
        jobs = JobsFeature(stage: stage, timer: timer, character: character)
    }

    // MARK: - Starting and stopping

    func start() {
        stage.saveConfig = { [weak self] config in self?.update(config) }
        stage.searchableProvider = { [weak self] in self?.searchable ?? [] }
        stage.onClose { [weak self] in
            guard let self = self else { return }
            self.askTask?.cancel()
            self.askTask = nil
            if self.ears.isListening { self.ears.stop { _ in } }
        }
        jobs.openBox = { [weak self] in self?.openBox() }
        wireModel()
        applyConfig()
        sounds.preload()
        ears.requestPermissions()
        sensor.onClick = { [weak self] in self?.capture.pull() }
        sensor.onDrop = { [weak self] things in self?.capture.handleDrop(things) }
        sensor.menuProvider = { [weak self] in self?.contextMenu() }
        sensor.start()
        controller.onSettings = { [weak self] in self?.openSettings() }
        controller.onDismiss = { [weak self] in
            self?.sounds.play(.close)
            self?.close()
        }
        controller.onEnter = { [weak self] in
            guard let self = self else { return }
            if self.model.screen == .jobs {
                self.jobs.addDraft()
            } else if self.model.screen == .timer {
                self.timer.startFromSetup()
            } else {
                self.submit(choosing: nil)
            }
        }
        jobs.start()
        refreshInstalledApps()
        if music.start() {
            #if DEBUG
            DebugHooks.start(model: model, music: music, settingsWindow: settingsWindow) { [weak self] in self?.openSettings() }
            #endif
        }
        if !TutorialWindow.hasBeenSeen {
            // A moment after launch, so it does not fight the permission prompts.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.showTutorial() }
        }
    }

    /// Scans for installed apps off the main thread, then keeps only the ones the catalog does not already open.
    func refreshInstalledApps() {
        guard config.includeInstalledApps else {
            installedApps = []
            return
        }
        let catalog = config.catalog
        DispatchQueue.global(qos: .utility).async {
            let found = AppIndex.scan()
            let entries = InstalledApps.entries(from: found, excluding: catalog)
            DispatchQueue.main.async { [weak self] in self?.installedApps = entries }
        }
    }

    /// What the box matches against: his own entries first, then every installed app.
    private var searchable: [CatalogEntry] {
        return config.includeInstalledApps ? config.catalog + installedApps : config.catalog
    }

    func showTutorial() {
        tutorialWindow.show(hotkeys: config.hotkeys, theme: model.theme)
    }

    func shutDown() {
        mouth.stop()
        capture.persistStash()
        JobsStore.save(jobs.jobDay)
    }

    /// Called by the settings window. Saves, then re-applies everything that depends on the config.
    func update(_ newConfig: Config) {
        stage.config = newConfig
        do {
            try ConfigStore.save(config)
        } catch {
            NSLog("Consigliere: could not save the config: \(error)")
        }
        applyConfig()
        refreshInstalledApps()
    }

    private func applyConfig() {
        music.apply()
        model.theme = NotchTheme(config.theme)
        controller.apply(model.theme)
        mouth.apply(config.theme.voice)
        sounds.apply(config.feedback)
        ears.setLocale(config.resolvedSpeechLocale())
        character.apply()
        ClockTimer.refreshIfStale()
        showMenuBarIcon(config.menuBarIcon)

        hotkeys.removeAll()
        let ok = [
            hotkeys.register(config.hotkeys.openBox, onDown: { [weak self] in self?.toggleBox() }),
            hotkeys.register(config.hotkeys.talk, onDown: { [weak self] in self?.startTalking() }, onUp: { [weak self] in self?.stopTalking() }),
            hotkeys.register(config.hotkeys.saveTab, onDown: { [weak self] in self?.capture.saveFrontTab() }),
            hotkeys.register(config.hotkeys.markPlace, onDown: { [weak self] in self?.capture.markMyPlace() })
        ]
        if ok.contains(false) { NSLog("Consigliere: a hotkey in the config could not be understood: \(config.hotkeys)") }

        // Gestures that need nothing typed: double-tap Command, double-tap Control, hold right Option.
        // (Not double-tap Option: the Claude app owns that one.)
        gestures.onDoubleCommand = { [weak self] in self?.toggleBox() }
        gestures.onDoubleControl = { [weak self] in self?.capture.saveFrontTab() }
        gestures.onDoubleShift = { [weak self] in self?.music.toggle() }
        gestures.onHoldStart = { [weak self] in self?.startTalking() }
        gestures.onHoldEnd = { [weak self] in self?.stopTalking() }
        gestures.apply(on: config.hotkeys.gestures)
    }

    private func wireModel() {
        model.onTextChange = { [weak self] text in self?.textChanged(text) }
        model.onSubmit = { [weak self] index in self?.submit(choosing: index) }
        model.onAnother = { [weak self] in self?.capture.pull(another: true) }
        model.onChoose = { [weak self] index in self?.stage.chosen(index) }
        model.onCopyCommand = { [weak self] in self?.copyCommand() }
        model.onTimerTap = { [weak self] in self?.timer.show() }
        model.onMusicTap = { [weak self] in self?.music.open() }
        model.onStopTimer = { [weak self] in self?.timer.stop() }
        model.onAddTime = { [weak self] seconds in self?.timer.addTime(seconds) }
        model.onTimerSet = { [weak self] seconds in self?.timer.setSetup(seconds) }
        model.onTimerStart = { [weak self] in self?.timer.startFromSetup() }
        model.onTimerPause = { [weak self] in self?.timer.pauseOrResume() }

        model.onGlanceOpen = { [weak self] index in self?.capture.openGlanceItem(index) }
        model.onGlanceTick = { [weak self] index in self?.capture.tickGlanceItem(index) }
        model.onGlanceButton = { [weak self] index in self?.capture.glanceButton(index) }
        model.onJobWaitingTap = { [weak self] in self?.jobs.show() }
        character.head.onClick = { [weak self] in self?.jobs.show() }
        character.head.rightClickMenu = { [weak self] in self?.contextMenu() }
        model.onJobToggle = { [weak self] id in self?.jobs.toggle(id) }
        model.onJobStart = { [weak self] id in self?.jobs.start(id) }
        model.onJobDelete = { [weak self] id in self?.jobs.delete(id) }
        model.onSettings = { [weak self] in self?.openSettings() }
        model.onFolderToggle = { [weak self] id in self?.jobs.toggleFolder(id) }
        model.onJobMove = { [weak self] id, group in self?.jobs.move(id, to: group) }
        model.onJobDraftChange = { [weak self] in self?.cancelAutoClose() }
        model.onCharacterTap = { [weak self] in self?.character.pet() }
    }

    // MARK: - The box

    private func toggleBox() {
        if controller.isOpen && model.screen == .input {
            sounds.play(.close)
            close()
        } else {
            openBox()
        }
    }

    private func openBox(listening: Bool = false) {
        cancelAutoClose()
        model.text = ""
        model.isListening = listening
        model.screen = .input
        textChanged("")
        controller.open(takeKeyboard: true)
        sounds.play(.open)
    }

    private func textChanged(_ text: String) {
        let decision = Matcher.match(text, catalog: searchable, usage: stage.usage)
        self.decision = decision
        model.selected = 0
        model.isUnknown = decision.mode == .nothing

        if decision.mode == .ask {
            model.rows = [NotchModel.Row(id: 0, title: "Ask: \(decision.query ?? "")", detail: "Ollama")]
            return
        }
        model.rows = decision.results.enumerated().map { index, hit in
            var title = hit.entry.shownName
            if decision.mode == .search, let query = decision.query, !query.isEmpty { title += "  ›  \(query)" }
            return NotchModel.Row(id: index, title: title, detail: Brain.whereItOpens(hit.entry, searching: decision.mode == .search, config: config))
        }
    }

    /// The small grey text on the right of a row: where this thing will open.
    private static func whereItOpens(_ entry: CatalogEntry, searching: Bool, config: Config) -> String {
        switch entry.kind {
        case .site:
            if searching { return "search" }
            return config.usesBrave ? "Brave, \(entry.profile ?? "personal")" : config.browserName
        case .app: return "app"
        case .path: return "Finder"
        case .tool:
            switch entry.target {
            case "note": return searching ? "Apple Notes" : "your notes"
            case "reminder": return searching ? "Apple Reminders" : "coming up"
            case "flip": return "the screen"
            case "help": return "the guide"
            case "pull": return "your stash"
            case "settings": return "settings"
            case "jobs": return searching ? "the books" : "today's jobs"
            case "done": return "the books"
            case "diary": return "apple notes"
            case "quiet": return "until tomorrow"
            case "music": return searching ? "music" : "play"
            case "playpause", "next": return "music"
            case "ipod": return "your music"
            case "louder", "quieter", "volume": return "volume"
            case "pet": return "your dragon"
            case "home": return "back in the notch"
            default: return "in the notch"
            }
        }
    }

    /// Enter, or a click on a row. `index` nil means "whichever row is highlighted".
    private func submit(choosing index: Int?) {
        let decision = self.decision ?? Matcher.match(model.text, catalog: searchable, usage: stage.usage)
        let chosen = index ?? model.selected

        switch decision.mode {
        case .empty where index == nil && model.rows.isEmpty:
            return
        case .nothing:
            sounds.play(.unknown)
            showLine(category: "unknown", target: nil)
            return
        default:
            break
        }

        let plan = decision.mode == .ask ? ActionPlan.make(from: decision) : ActionPlan.make(from: decision, choosing: chosen)
        guard let plan = plan else { return }
        run(plan)
    }

    // MARK: - Doing things

    private func run(_ plan: ActionPlan) {
        switch plan {
        case .openURL, .openApp, .openPath:
            // Rule 1: the thing opens first.
            Opener.run(plan, config: config)
            count(plan.entryName)
            jobs.opened(plan.entryName)
            showLine(category: plan.lineCategory, target: plan.entryName)

        case .openTool(let tool, let argument, let entry):
            count(entry)
            switch tool {
            case "timer": timer.command(argument, entry: entry)
            case "note": capture.note(argument, entry: entry)
            case "reminder": capture.reminder(argument, entry: entry)
            case "pull": capture.pull(fromBox: true)
            case "flip": flipScreen(entry: entry)
            case "help":
                close()
                showTutorial()
            case "settings":
                close()
                settingsWindow.show(brain: self)
            case "jobs": jobs.command(argument)
            case "done": jobs.doneCommand(argument)
            case "diary": jobs.diary(argument)
            case "quiet": jobs.quietForToday()
            case "music": music.command(argument)
            case "ipod": music.open(wheel: true)
            case "playpause", "next", "louder", "quieter", "volume": music.control(tool, argument)
            case "pet": character.pet()
            case "home": character.sendHome()
            default:
                sounds.play(.unknown)
                showLine(category: "unknown", target: nil)
            }

        case .ask(let question):
            ask(question)
        }
    }

    private func count(_ entryName: String) {
        stage.count(entryName)
    }

    // MARK: - Lines

    private func showLine(category: String, target: String?, text: String? = nil, alwaysSpeak: Bool = false, hold: Double? = nil) {
        stage.showLine(category: category, target: target, text: text, alwaysSpeak: alwaysSpeak, hold: hold)
    }

    private func closeAfter(_ seconds: Double) {
        stage.closeAfter(seconds)
    }

    private func cancelAutoClose() {
        stage.cancelAutoClose()
    }

    private func close() {
        stage.close()
    }

    // MARK: - Talking

    private func startTalking() {
        guard !ears.isListening else { return }
        talkSerial += 1
        mouth.stop()
        openBox(listening: true)
        let hints = searchable.flatMap { $0.keys }
        ears.start(hints: hints, keepSound: config.gnani.on && GnaniClient.hasKey) { [weak self] heard in
            guard let self = self, self.model.isListening else { return }
            self.model.text = heard
        }
    }

    private func stopTalking() {
        guard ears.isListening else { return }
        ears.stop { [weak self] appleHeard in
            guard let self = self else { return }
            let sound = self.ears.takeSound()
            guard self.config.gnani.on, !sound.samples.isEmpty else {
                self.heardWhileTalking(appleHeard)
                return
            }
            // Apple's words stay in the box while Gnani listens to the clip; whichever is better is acted on.
            self.model.text = appleHeard
            let hints = self.searchable.flatMap { $0.keys }
            let gnaniConfig = self.config.gnani
            let talk = self.talkSerial
            Task { @MainActor [weak self] in
                let reply = await GnaniClient.transcribe(samples: sound.samples, rate: sound.rate, hints: hints, config: gnaniConfig)
                // Closed the box, or started talking again, while Gnani was listening: this answer is stale.
                guard let self = self, self.talkSerial == talk, self.model.isListening else { return }
                self.heardWhileTalking(Gnani.choose(gnani: reply, apple: appleHeard))
            }
        }
    }

    /// What to do with the words once talking is over, whoever heard them.
    private func heardWhileTalking(_ heard: String) {
        model.isListening = false
        let text = heard.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            close()
            return
        }
        model.text = text
        textChanged(text)
        // Opening the wrong thing is worse than opening nothing: only act by itself when sure.
        if decision?.confident == true {
            submit(choosing: nil)
        }
    }

    // MARK: - Flipping the screen

    private func flipScreen(entry: String) {
        close()
        // Let the notch get out of the way before the whole screen turns. ScreenRotator then checks that
        // the screen really moved, trying other ways of asking if it did not (which can take a couple of
        // seconds with an HDMI screen plugged in), so the line is only said once it has actually turned.
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            let outcome = await ScreenRotator.toggleOneEighty()
            guard let self = self else { return }
            switch outcome {
            case .rotated:
                self.stage.speak("open_tool", target: entry)
            case .busy:
                break
            case .failed(let problem):
                self.sounds.play(.unknown)
                self.showLine(category: "unknown", target: nil, text: problem, hold: 6)
            }
        }
    }

    // MARK: - Ask

    private func ask(_ question: String) {
        cancelAutoClose()
        askTask?.cancel()
        model.question = question
        model.answerText = ""
        model.answerCommand = nil
        model.didCopy = false
        model.isThinking = true
        model.screen = .answer
        if !controller.isOpen { controller.open(takeKeyboard: true) }

        // The clipboard is only read, and only sent, when the question points at it ("explain this").
        let clip = Ask.wantsClipboard(question) ? NSPasteboard.general.string(forType: .string) : nil
        let settings = config.ask

        askTask = Task { @MainActor [weak self] in
            let text: String
            var command: String? = nil
            do {
                let answer = try await AskClient.ask(question: question, clip: clip, config: settings)
                text = answer.text
                command = answer.command
            } catch {
                text = AskClient.explain(error)
            }
            guard let self = self, !Task.isCancelled, self.model.screen == .answer else { return }
            self.model.isThinking = false
            self.model.answerText = text
            self.model.answerCommand = command
            self.sounds.play(.answer)
            self.stage.speak("explained")
        }
    }

    private func copyCommand() {
        guard let command = model.answerCommand else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
        model.didCopy = true
    }

    // MARK: - The right-click menu, and a test line for the settings window

    /// The settings window, from the gear, Command-comma, the menu bar icon or the right-click menu.
    /// The notch closes first, so the window is not hidden behind it and gets the keyboard.
    private func openSettings() {
        if controller.isOpen { close() }
        settingsWindow.show(brain: self)
    }

    private var statusItem: NSStatusItem?
    private let statusMenu = StatusMenu()

    /// The menu bar icon: the same menu as a right-click on the notch, but always there to click.
    private func showMenuBarIcon(_ on: Bool) {
        guard on else {
            if let item = statusItem { NSStatusBar.system.removeStatusItem(item) }
            statusItem = nil
            return
        }
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Consigliere")
        item.button?.toolTip = "Consigliere"
        // Built fresh each time it opens, so "Mute him" and "Cancel the timer" are up to date.
        statusMenu.build = { [weak self] in self?.contextMenu() }
        item.menu = statusMenu.menu
        statusItem = item
    }

    private func contextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(MenuAction("Music") { [weak self] in self?.music.open() })

        menu.addItem(MenuAction("Settings…") { [weak self] in self?.openSettings() })
        menu.addItem(MenuAction(mouth.isMuted ? "Let him talk" : "Mute him") { [weak self] in
            guard let self = self else { return }
            self.mouth.isMuted.toggle()
            if self.mouth.isMuted { self.mouth.stop() }
            self.showLine(category: self.mouth.isMuted ? "muted_on" : "muted_off", target: nil, alwaysSpeak: !self.mouth.isMuted)
        })
        if timer.isRunning {
            menu.addItem(MenuAction("Cancel the timer") { [weak self] in self?.timer.cancel() })

        }
        // Only in copies with a real update key (downloaded releases); see Updater.swift.
        if updater.isAvailable {
            menu.addItem(MenuAction("Check for Updates…") { [weak self] in self?.updater.checkForUpdates() })
        }
        menu.addItem(.separator())
        menu.addItem(MenuAction("Quit Consigliere") { NSApp.terminate(nil) })
        return menu
    }

    func sayTestLine(with voice: VoiceTheme) {
        mouth.apply(voice)
        mouth.say(text: "Opening YouTube. Mamma mia.")
    }
}

/// A menu item that runs a closure, so the menu needs no target-action plumbing.
final class MenuAction: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) {
        fatalError("not used")
    }

    @objc private func fire() {
        run()
    }
}

/// The menu bar icon's menu. macOS asks for its items just before it opens; they are copied from a freshly
/// built menu each time, so they always match the moment (muted or not, a timer running or not).
final class StatusMenu: NSObject, NSMenuDelegate {
    let menu = NSMenu()
    var build: () -> NSMenu? = { nil }

    override init() {
        super.init()
        menu.delegate = self
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let fresh = build() else { return }
        for item in fresh.items {
            fresh.removeItem(item)
            menu.addItem(item)
        }
    }
}
