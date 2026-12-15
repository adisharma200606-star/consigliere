import AppKit
import ConsigliereCore

/// The Brain connects everything. It is the only class that knows about all the others.
///
///   hotkeys, the notch sensor  ->  Brain  ->  ConsigliereCore decides  ->  a feature acts  ->  notch, voice, sounds
///
/// Since December 2026 it is a router: it owns the box (typing and talking), decides what Enter means, and hands
/// the work to a feature (Features/) or a tool (Tools/). Each feature keeps its own state; what they all share,
/// the notch, the sounds, the voice and the lines, is the `Stage`.
///
/// Two rules shape almost everything:
///   1. The action happens first. The line, the sound and the voice come after and never hold it up.
///   2. He never speaks first. Everything starts from something the person did.
@MainActor
final class Brain {
    /// The notch, sounds, voice, lines and settings every feature shares.
    private let stage: Stage
    var config: Config { stage.config }

    // The features, each with its own state.
    private let timer: TimerFeature
    private let capture: CaptureFeature
    private let music: MusicFeature
    private let character: CharacterFeature
    private let jobs: JobsFeature
    private let asking: AskFeature
    /// His own commands in ~/.consigliere/commands (docs/COMMANDS.md).
    let commands: CommandLibrary
    /// Every built-in tool, found by the target of its catalog entry.
    private var tools = ToolRegistry<any Tool>()

    // The parts.
    private var model: NotchModel { stage.model }
    private var controller: NotchController { stage.controller }
    private let sensor = NotchSensor()
    private let hotkeys = HotkeyCenter()
    private let ears = Ears()
    private let gestures = KeyGestures()
    private let settingsWindow = SettingsWindow()
    private let tutorialWindow = TutorialWindow()
    /// Sparkle, for copies downloaded from GitHub Releases. Off until the signing key is set up.
    private let updater = Updater()

    /// Every installed app, as catalog entries. Filled in shortly after launch.
    private var installedApps: [CatalogEntry] = []
    /// What the box decided for the text in it right now.
    private var decision: Decision?
    /// Counts each hold-to-talk, so a late answer from Gnani for an earlier one is ignored.
    private var talkSerial = 0

    init() {
        stage = Stage(config: Brain.loadConfig())
        timer = TimerFeature(stage: stage)
        capture = CaptureFeature(stage: stage)
        music = MusicFeature(stage: stage)
        character = CharacterFeature(stage: stage)
        jobs = JobsFeature(stage: stage, timer: timer, character: character)
        asking = AskFeature(stage: stage)
        commands = CommandLibrary()

    }

    // MARK: - Starting and stopping

    func start() {
        stage.saveConfig = { [weak self] config in self?.update(config) }
        stage.searchableProvider = { [weak self] in self?.searchable ?? [] }
        stage.onClose { [weak self] in
            guard let self = self, self.ears.isListening else { return }
            self.ears.stop { _ in }
        }
        jobs.openBox = { [weak self] in self?.openBox() }
        tools = Toolbox.registry(timer: timer, capture: capture, jobs: jobs, music: music, character: character,
                                 scripts: ScriptTool(stage: stage, commands: commands), stage: stage,
                                 showTutorial: { [weak self] in self?.showTutorial() },
                                 showSettings: { [weak self] in
                                     guard let self = self else { return }
                                     self.settingsWindow.show(brain: self)
                                 })
        commands.reload()
        wireModel()
        applyConfig()
        stage.sounds.preload()
        // No permission prompts at launch: the setup explains them first (`PermissionsPage.swift`).
        // "Log in to Spotify" in the player before Spotify is set up: show the step-by-step card instead.
        NotificationCenter.default.addObserver(forName: SpotifyAuth.openSetup, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.openSettings(page: .music) }
        }
        sensor.onClick = { [weak self] in self?.capture.pull() }
        sensor.onDrop = { [weak self] things in self?.capture.handleDrop(things) }
        sensor.menuProvider = { [weak self] in self?.contextMenu() }
        sensor.start()
        controller.onSettings = { [weak self] in self?.openSettings() }
        controller.onDismiss = { [weak self] in
            self?.stage.sounds.play(.close)
            self?.stage.close()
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
        Task.detached(priority: .utility) { [weak self] in
            let entries = InstalledApps.entries(from: AppIndex.scan(), excluding: catalog)
            await self?.use(installedApps: entries)
        }
    }

    private func use(installedApps entries: [CatalogEntry]) {
        installedApps = entries
    }


    /// What the box matches against: his own entries first, then his commands, then every installed app.
    private var searchable: [CatalogEntry] {
        let own = config.catalog + commands.entries
        return config.includeInstalledApps ? own + installedApps : own
    }

    func showTutorial() {
        tutorialWindow.show(hotkeys: config.hotkeys, theme: model.theme)
    }

    func shutDown() {
        stage.mouth.stop()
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
        stage.mouth.apply(config.theme.voice)
        stage.sounds.apply(config.feedback)
        ears.setLocale(config.resolvedSpeechLocale())
        character.apply()
        // The list's opening time or the fly-out setting may have changed: work out the next look at the jobs again.
        jobs.scheduleCheck()
        // Reminders, the calendar or Notes switched on or changed: one sync round now (and the first ask for access).
        jobs.sync.settingsChanged()
        ClockTimer.refreshIfStale()

        hotkeys.removeAll()
        let ok = [
            hotkeys.register(config.hotkeys.openBox, onDown: { [weak self] in self?.toggleBox() }),
            // With the tap shortcuts on, holding right Option is the way to talk, and the typed talk shortcut is
            // off: two ways to start listening meant it started when Adi did not mean it to (15 Dec 2026).
            config.hotkeys.gestures ? true : hotkeys.register(config.hotkeys.talk, onDown: { [weak self] in self?.startTalking() }, onUp: { [weak self] in self?.stopTalking() }),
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
        gestures.onHoldCancel = { [weak self] in self?.cancelTalking() }
        gestures.apply(on: config.hotkeys.gestures)
    }

    /// What each button and row in the notch calls. The views only ever call these closures.
    private func wireModel() {
        model.onTextChange = { [weak self] text in self?.textChanged(text) }
        model.onSubmit = { [weak self] index in self?.submit(choosing: index) }
        model.onAnother = { [weak self] in self?.capture.pull(another: true) }
        model.onChoose = { [weak self] index in self?.stage.chosen(index) }
        model.onCopyCommand = { [weak self] in self?.asking.copyCommand() }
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
        model.onJobDraftChange = { [weak self] in self?.stage.cancelAutoClose() }
        model.onCharacterTap = { [weak self] in self?.character.pet() }
    }

    // MARK: - The box

    private func toggleBox() {
        if controller.isOpen && model.screen == .input {
            stage.sounds.play(.close)
            stage.close()
        } else {
            openBox()
        }
    }

    private func openBox(listening: Bool = false) {
        stage.cancelAutoClose()
        model.text = ""
        model.isListening = listening
        model.screen = .input
        textChanged("")
        controller.open(takeKeyboard: true)
        stage.sounds.play(.open)
    }

    private func textChanged(_ text: String) {
        let decision = Matcher.match(text, catalog: searchable, usage: stage.usage)
        self.decision = decision
        model.selected = 0
        model.isUnknown = decision.mode == .nothing

        if decision.mode == .ask {
            model.rows = [NotchModel.Row(id: 0, title: "Ask: \(decision.query ?? "")", detail: config.ask.askProvider.displayName)]
            return
        }
        model.rows = decision.results.enumerated().map { index, hit in
            var title = hit.entry.shownName
            if decision.mode == .search, let query = decision.query, !query.isEmpty { title += "  ›  \(query)" }
            return NotchModel.Row(id: index, title: title, detail: whereItOpens(hit.entry, searching: decision.mode == .search))
        }
    }

    /// The small grey text on the right of a row: where this thing will open.
    private func whereItOpens(_ entry: CatalogEntry, searching: Bool) -> String {
        switch entry.kind {
        case .site:
            if searching { return "search" }
            return config.usesBrave ? "Brave, \(entry.profile ?? "personal")" : config.browserName
        case .app: return "app"
        case .path: return "Finder"
        case .tool: return tools.handler(for: entry.target)?.subtitle(searching: searching) ?? "in the notch"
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
            stage.sounds.play(.unknown)
            stage.showLine(category: "unknown", target: nil)
            return
        default:
            break
        }

        let plan = decision.mode == .ask ? ActionPlan.make(from: decision) : ActionPlan.make(from: decision, choosing: chosen)
        guard let plan = plan else { return }
        run(plan)
    }

    private func run(_ plan: ActionPlan) {
        switch plan {
        case .openURL, .openApp, .openPath:
            // Rule 1: the thing opens first.
            Opener.run(plan, config: config)
            stage.count(plan.entryName)
            jobs.opened(plan.entryName)
            stage.showLine(category: plan.lineCategory, target: plan.entryName)

        case .openTool(let tool, let argument, let entry):
            stage.count(entry)
            guard let handler = tools.handler(for: tool) else {
                stage.sounds.play(.unknown)
                stage.showLine(category: "unknown", target: nil)
                return
            }
            handler.run(ToolCall(tool: tool, argument: argument, entry: entry))

        case .ask(let question):
            asking.ask(question)
        }
    }

    // MARK: - Talking

    private func startTalking() {
        guard !ears.isListening else { return }
        talkSerial += 1
        stage.mouth.stop()
        openBox(listening: true)
        let hints = searchable.flatMap { $0.keys }
        ears.start(hints: hints, keepSound: config.gnani.on && GnaniClient.hasKey) { [weak self] heard in
            guard let self = self, self.model.isListening else { return }
            self.model.text = heard
        }
    }

    /// Right Option was part of a shortcut, not talking: stop listening, throw the words away, close quietly.
    private func cancelTalking() {
        guard ears.isListening else { return }
        talkSerial += 1
        ears.stop { [weak self] _ in
            guard let self = self else { return }
            _ = self.ears.takeSound()
            self.model.isListening = false
            self.stage.close()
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
                // Says in the box who was listened to, so it is plain whether Gnani or Apple heard him.
                var gnaniHeard = false
                if case .words(let text)? = reply, !text.isEmpty { gnaniHeard = true }
                self.model.inputHint = gnaniHeard ? "heard by gnani" : "heard by apple"
                self.heardWhileTalking(Gnani.choose(gnani: reply, apple: appleHeard))
            }
        }
    }

    /// What to do with the words once talking is over, whoever heard them.
    private func heardWhileTalking(_ heard: String) {
        model.isListening = false
        let text = heard.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            stage.close()
            return
        }
        model.text = text
        textChanged(text)
        // Opening the wrong thing is worse than opening nothing: only act by itself when sure.
        if decision?.confident == true {
            submit(choosing: nil)
        }
    }

    // MARK: - Settings, the right-click menu, and a test line for the settings window

    /// The settings window, from the gear in the box, Command-comma, or the right-click menu (on his head or the notch).
    /// The notch closes first, so the window is not hidden behind it and gets the keyboard.
    private func openSettings(page: SettingsPage? = nil) {
        if controller.isOpen { stage.close() }
        settingsWindow.show(brain: self, page: page)
    }

    private func contextMenu() -> NSMenu {
        let menu = NSMenu()
        let mouth = stage.mouth
        menu.addItem(MenuAction("Music") { [weak self] in self?.music.open() })
        menu.addItem(MenuAction("Settings…") { [weak self] in self?.openSettings() })
        menu.addItem(MenuAction(mouth.isMuted ? "Let him talk" : "Mute him") { [weak self] in
            guard let self = self else { return }
            mouth.isMuted.toggle()
            if mouth.isMuted { mouth.stop() }
            self.stage.showLine(category: mouth.isMuted ? "muted_on" : "muted_off", target: nil, alwaysSpeak: !mouth.isMuted)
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
        stage.mouth.apply(voice)
        stage.mouth.say(text: "Opening YouTube. Mamma mia.")
    }
}
