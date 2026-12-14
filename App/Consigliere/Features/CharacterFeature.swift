import AppKit
import ConsigliereCore

/// The character: his head in the menu bar, the window he flies around the screen in, his card, and what he
/// says when something is done to him (petted, thrown, fetched).
///
/// He never decides anything about jobs himself. `JobsFeature` tells him when to fly out and what card to
/// show, and hears back through the `on...` closures when he is clicked or given up on.
@MainActor
final class CharacterFeature {
    private let stage: Stage
    private var model: NotchModel { stage.model }
    private var config: Config { stage.config }

    private let roamer = Roamer()
    private let jobCard = JobCard()
    /// His head in the menu bar (it used to sit in a wing beside the notch). Its click is wired by the Brain.
    let head = MenuBarHead()

    // What the jobs want to hear about. Set by JobsFeature.
    /// He was clicked while out about a job.
    var onClicked: () -> Void = {}
    /// Nobody clicked him before he gave up and flew home.
    var onGaveUp: () -> Void = {}
    var onCardButton: (Int) -> Void = { _ in }
    var onCardDismissed: () -> Void = {}
    /// "go home" while he was out about a job: that counts as "not now".
    var onSentHomeFromJob: () -> Void = {}
    /// His right-click menu while he is out about a job (not playing).
    var workMenu: () -> NSMenu = { NSMenu() }

    /// Whether the head log was written since launch, and whether the head was last put in the menu bar
    /// (false only while he is out playing).
    private var wroteHeadLog = false
    private var headShown = false
    /// The active jobs the head was last told about, so it can be put back the moment he gets home.
    private var lastActiveJobs: [String] = []

    init(stage: Stage) {
        self.stage = stage
        roamer.onClick = { [weak self] in self?.onClicked() }
        roamer.onGaveUp = { [weak self] in self?.onGaveUp() }
        roamer.menuProvider = { [weak self] in self?.menu() }
        roamer.onPetted = { [weak self] in self?.say("petted", always: false) }
        roamer.onThrown = { [weak self] in self?.say("thrown", always: true) }
        roamer.onFetched = { [weak self] in self?.say("fetched", always: true) }
        // The head hides the moment he leaves the notch and comes back the moment he is home.
        roamer.onOutChanged = { [weak self] in
            guard let self = self else { return }
            self.refreshHead(activeJobs: self.lastActiveJobs)
        }
        jobCard.onButton = { [weak self] index in self?.onCardButton(index) }
        jobCard.onDismiss = { [weak self] in self?.onCardDismissed() }
    }

    /// Called whenever the settings change: his frames may come from a new folder.
    func apply() {
        model.character = CharacterFrames.load(folder: config.character.folder, facesLeft: config.character.facesLeft)
        head.use(model.character)
    }

    // MARK: - Out of the notch about a job

    var isOut: Bool { roamer.isOut }
    var isCardOpen: Bool { jobCard.isOpen }

    /// Out he flies. No sound, no voice: rule 4.
    func flyOut(level: Int) {
        roamer.flyOut(level: level, size: CGFloat(config.character.size), frames: model.character,
                      roamSeconds: config.jobs.roamMinutes * 60)
    }

    func goHome() {
        roamer.goHome()
    }

    /// He was clicked: he stops where he is.
    func hold() {
        roamer.hold()
    }

    /// His card, beside him.
    func showCard(line: String, title: String, detail: String, buttons: [String]) {
        jobCard.show(line: line, title: title, detail: detail, buttons: buttons, theme: model.theme, beside: roamer.frame)
    }

    func closeCard() {
        jobCard.close()
    }

    private func menu() -> NSMenu {
        guard roamer.isPlaying else { return workMenu() }
        let menu = NSMenu()
        menu.addItem(MenuAction("Follow me") { [weak self] in
            self?.roamer.startFollowing()
            self?.say("follow_on", always: true)
        })
        menu.addItem(MenuAction("Fetch") { [weak self] in self?.roamer.startFetch() })
        menu.addItem(.separator())
        menu.addItem(MenuAction("Go home") { [weak self] in
            self?.say("pet_bye", always: true)
            self?.roamer.goHome()
        })
        return menu
    }

    // MARK: - The dragon, out to play

    /// "pet": he flies out of the notch to be played with. Already out playing: he comes to the cursor.
    /// Out about a job: he is already here; click him for the job.
    func pet() {
        stage.close()
        if roamer.isOut && !roamer.isPlaying { return }
        let wasOut = roamer.isOut
        roamer.comeOutToPlay(size: CGFloat(config.character.size), frames: model.character)
        if !wasOut { say("pet_hello", always: true) }
    }

    /// "go home", "go back", "scram": wherever he is, back into the notch. Out about a job, it counts as
    /// "not now" (like closing his card), not as ignoring him.
    func sendHome() {
        stage.close()
        guard roamer.isOut else {
            stage.showLine(category: "unknown", target: nil, text: "He's already home.", hold: 1.8)
            return
        }
        if roamer.isPlaying {
            say("pet_bye", always: true)
        } else {
            jobCard.close()
            onSentHomeFromJob()
        }
        roamer.goHome()
    }

    /// A line from him while he is out: always in his speech bubble, spoken like any other line.
    /// `always` for answers to something you just did to him; petting uses the usual frequency dial.
    private func say(_ category: String, always: Bool) {
        guard let pick = stage.pickLine(category, frequency: always ? 1 : nil) else { return }
        roamer.say(pick.text)
        if config.speak { stage.mouth.say(pick) }
    }

    // MARK: - His head in the menu bar

    /// Puts the head in the menu bar (moving if a job is active, still if not). Does nothing unless something
    /// changed, so it is cheap to call whenever the jobs are saved. `activeJobs` are the titles of the jobs
    /// not ticked off and not skipped.
    func refreshHead(activeJobs: [String]) {
        lastActiveJobs = activeJobs
        let showHead = !roamer.isOut
        let waiting = !activeJobs.isEmpty
        guard model.jobWaiting != waiting || headShown != showHead || !wroteHeadLog else { return }
        model.jobWaiting = waiting
        headShown = showHead
        head.show(showHead, waiting: waiting)
        writeHeadLog(showHead: showHead, activeJobs: activeJobs)
    }

    /// Whether his head is beside the notch, and why, written to ~/.consigliere/notch.log each time it changes
    /// (and once after launch). If he is missing while a job is due, `cat ~/.consigliere/notch.log` shows which
    /// build is running and what it decided, so the cause never has to be guessed again.
    private func writeHeadLog(showHead: Bool, activeJobs due: [String]) {
        wroteHeadLog = true
        let build = Bundle.main.object(forInfoDictionaryKey: "ConsigliereCommit") as? String ?? "unknown build"
        // Built in small pieces: one long expression is too much for the Swift compiler to work out quickly.
        let stamp = ISO8601DateFormatter().string(from: Date())
        let head: String = showHead ? (!due.isEmpty ? "SHOWN, moving" : "SHOWN, still") : "hidden"
        let dueText: String = due.isEmpty ? "none" : due.joined(separator: ", ")
        let out: Bool = roamer.isOut
        let flyOut: Bool = config.character.roam
        let hasNotch: Bool = NotchController.preferredScreen.consigliereNotchFrame != nil
        var line = "\(stamp) build \(build): head \(head)"
        line += " · active jobs: \(dueText)"
        line += " · out on screen: \(out) · fly-out setting: \(flyOut)"
        line += " · notch on this screen: \(hasNotch)\n"
        let url = ConsiglierePaths.configDirectory.appendingPathComponent("notch.log")
        // Keep the last 200 lines so the file never grows without end.
        let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        let lines: [String] = old.split(separator: "\n", omittingEmptySubsequences: true).suffix(199).map { String($0) }
        let text: String = (lines + [line.trimmingCharacters(in: .newlines)]).joined(separator: "\n") + "\n"
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }
}
