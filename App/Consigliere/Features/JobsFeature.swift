import AppKit
import ConsigliereCore

/// The day's jobs, Sopranos style: the checklist, "jobs read 30 min", "done read", starting a job (its starter
/// opens first, then its timer), folders, smart jobs, and the diary note for the day.
///
/// Each job has a "starter", the thing "start it" opens, because the incentive is taking away the first step,
/// not guilt. Coming out of the notch about a job, and the once-a-day list, are in JobsFeature+Nudges.swift.
@MainActor
final class JobsFeature {
    let stage: Stage
    let timer: TimerFeature
    let character: CharacterFeature
    var model: NotchModel { stage.model }
    var config: Config { stage.config }

    /// Today's jobs (~/.consigliere/jobs.json). Rolled over to a new day at 04:00, unfinished jobs carried along.
    var jobDay: JobDay
    /// What he is out of the notch about, while he is.
    var outNudge: Nudge?
    /// The next look at the jobs (`check`). One timer, set for the next moment something can change; see
    /// `scheduleCheck`.
    private var checkTimer: Timer?
    /// False until `start`, so a config change during launch does not set the timer before the jobs are wired up.
    private var started = false
    private var observers: [NSObjectProtocol] = []
    /// A job that has nothing to open yet. Whatever he opens next from the box becomes its starter.
    private var pendingBindJobID: String?
    /// Jobs being asked about right now, so a quick second Enter does not ask (and pay) twice.
    private var sortingJobIDs = Set<String>()

    /// Opens the box, empty, to ask what opens a job. Set by the Brain.
    var openBox: () -> Void = {}
    /// Reminders, a calendar and Notes (Settings → Jobs → Sync). Runs after every save, never before.
    let sync: JobsSyncFeature

    init(stage: Stage, timer: TimerFeature, character: CharacterFeature) {
        self.stage = stage
        self.timer = timer
        self.character = character
        sync = JobsSyncFeature(stage: stage)
        jobDay = Jobs.rollover(JobsStore.load(), to: Jobs.dayKey(ReminderParser.wall(from: Date())))
        JobsStore.save(jobDay)
    }

    var nowWall: Int {
        return ReminderParser.wall(from: Date())
    }

    /// Wires up the character and the timer, sets the first look at the jobs, and puts his head in the menu bar.
    func start() {
        stage.onClose { [weak self] in self?.pendingBindJobID = nil }
        timer.onJobTimeUp = { [weak self] id in
            guard let self = self, let job = self.jobDay.job(id), job.status == .started else { return false }
            self.askIfDone(job)
            return true
        }
        character.onClicked = { [weak self] in self?.characterClicked() }
        character.onGaveUp = { [weak self] in self?.characterGaveUp() }
        character.onCardButton = { [weak self] index in self?.cardButton(index) }
        character.onCardDismissed = { [weak self] in self?.cardDismissed() }
        character.onSentHomeFromJob = { [weak self] in self?.outNudge = nil }
        character.workMenu = { [weak self] in self?.characterMenu() ?? NSMenu() }
        started = true
        watchTheClock()
        scheduleCheck()
        // He is in the menu bar from launch, not only after the first check.
        refreshHead()
        sync.read = { [weak self] in
            self?.roll()
            return self?.jobDay
        }
        sync.write = { [weak self] day in self?.takeFromSync(day) }
        sync.start()
    }

    func save() {
        JobsStore.save(jobDay)
        // The head starts or stops moving the moment the list changes, not at the next check.
        refreshHead()
        // A change to the day (a new day, the list opened, "quiet") can move the next moment worth looking.
        scheduleCheck()
        // Last, and only scheduled: the sync runs about a second after the change, never in its way (rule 1).
        sync.changed()
    }

    /// A day the sync changed: a job ticked, renamed, added or deleted in Reminders, or an id noted. Saved and
    /// shown, silently (rule 4), and not handed back to the sync, which already knows.
    private func takeFromSync(_ day: JobDay) {
        // A job ticked or deleted on the phone while its timer runs: the timer goes too.
        for old in jobDay.jobs where old.status == .started {
            if day.job(old.id)?.status != .started { timer.cancel(ifJob: old.id) }
        }
        jobDay = day
        JobsStore.save(jobDay)
        refreshHead()
        scheduleCheck()
        if model.screen == .jobs { refreshRows() }
    }

    // MARK: - When to look

    /// Sets the one timer for the next look at the jobs.
    ///
    /// Why not every 30 seconds, as until December 2026: on most days nothing can change except at a few known
    /// moments (04:00, when the list is due, the first time he is at the Mac after that). Waking the app 2,880
    /// times a day to find nothing new costs battery for no gain. `Jobs.nextCheck` (in ConsigliereCore, tested)
    /// works out the next moment that matters; it still answers "30 seconds" whenever the answer depends on
    /// whether he is at the Mac, so nothing happens later than it used to. It never waits more than 5 minutes.
    ///
    /// `settle`: wait at least this long (after a wake, so the screens settle first).
    func scheduleCheck(settle: TimeInterval = 0) {
        guard started else { return }
        let now = nowWall
        let next = Jobs.nextCheck(jobDay, now: now, settings: config.jobs.settings,
                                  listOpens: !config.jobs.openListAt.isEmpty, fliesOut: config.character.roam)
        // At least a second, so a moment that has only just passed can never set off a fast loop.
        let seconds = max(Double(next - now) / 1000, settle, 1)
        checkTimer?.invalidate()
        checkTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.check() }
        }
    }

    /// The things that move the clock without the timer knowing.
    ///
    /// A timer's countdown stops while the Mac sleeps, so after a night asleep it would go off hours late: on
    /// waking, work the next moment out again (a few seconds in, once the screens have settled; the notch
    /// rebuilds itself 1.5 seconds after a wake). Setting the clock or travelling to another time zone moves the
    /// wall clock, which every job time is measured on.
    private func watchTheClock() {
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append(workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.scheduleCheck(settle: 3) }
        })
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.scheduleCheck() }
            })
        }
    }

    /// Past 04:00, a new job day starts and whatever was not finished comes along, owed one more day.
    func roll() {
        let key = Jobs.dayKey(nowWall)
        guard jobDay.day != key else { return }
        jobDay = Jobs.rollover(jobDay, to: key)
        save()
    }

    /// Puts his head in the menu bar, moving if a job is active (not ticked off and not skipped).
    func refreshHead() {
        let active = jobDay.jobs.filter { $0.status == .open || $0.status == .started }
        character.refreshHead(activeJobs: active.map(\.title))
    }

    // MARK: - The checklist

    /// "jobs read 30 min, swift course, duolingo by 10pm", or "jobs" on its own for the list.
    func command(_ argument: String?) {
        roll()
        let words = (argument ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if words.isEmpty {
            show()
            return
        }
        let drafts = Jobs.parse(words, nowWall: nowWall, catalog: stage.searchable, bindings: config.jobs.bindings, groups: config.jobs.groups)
        guard !drafts.isEmpty else {
            stage.refuse("I could not find a job in that.", hold: 2.6)
            return
        }
        let ids = jobDay.add(drafts, now: nowWall)
        save()
        sortWithAsk(ids)
        stage.sounds.play(.captured)
        // Say back what was understood, so a misread never goes unnoticed: "read · duolingo by 22:00".
        let said = drafts.map { draft in draft.title + (draft.dueWall.map { " by \(Jobs.clockText($0))" } ?? "") }
        stage.showLine(category: "job_added", target: nil, text: "on the books: " + said.joined(separator: " · "), hold: 3.4)
    }

    /// The checklist. It stays open while you work in it. `byItself` is the once-a-day opening: then it does not
    /// take the keyboard (you may be typing somewhere else) and closes after a minute if you never touch it.
    func show(byItself: Bool = false) {
        roll()
        stage.cancelAutoClose()
        model.jobDraft = ""
        refreshRows()
        model.screen = .jobs
        stage.controller.open(takeKeyboard: !byItself)
        if byItself { stage.closeAfter(60) }
    }

    private static let dateFormat: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE d MMMM"
        return formatter
    }()

    private func refreshRows() {
        model.jobsDate = JobsFeature.dateFormat.string(from: Date())
        let done = jobDay.jobs.filter { $0.status == .done }.count
        model.jobsCount = jobDay.jobs.isEmpty ? "" : "\(done) of \(jobDay.jobs.count) done"
        model.jobGroups = config.jobs.groups
        let folded = collapsedFolders
        let searchable = stage.searchable
        let sections = Jobs.sections(jobDay, groups: config.jobs.groups, now: nowWall)
        model.jobFolders = sections.map { section in
            let rows = section.ids.compactMap { jobDay.job($0) }.map { job -> NotchModel.JobRow in
                let canStart = job.starter.map { name in searchable.contains { $0.name == name } } ?? false
                return NotchModel.JobRow(id: job.id, title: job.title, detail: describe(job), done: job.status == .done,
                                         canStart: canStart, group: job.group)
            }
            // With no folders set up there is one section and no header: the plain list, as before.
            let title = config.jobs.groups.isEmpty ? nil : (section.group ?? "other")
            let id = section.group?.lowercased() ?? ""
            var summary = section.left == 0 ? "all done" : "\(section.left) left"
            if section.due > 0 { summary += " · \(section.due) due" }
            return NotchModel.JobFolder(id: id, title: title, summary: summary, hasDue: section.due > 0,
                                        collapsed: title != nil && folded.contains(id), rows: rows)
        }
    }

    /// Enter on the checklist: whatever is in the field goes on the books, and the field is ready for more.
    func addDraft() {
        roll()
        stage.cancelAutoClose()
        let text = model.jobDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let drafts = Jobs.parse(text, nowWall: nowWall, catalog: stage.searchable, bindings: config.jobs.bindings, groups: config.jobs.groups)
        guard !drafts.isEmpty else {
            stage.sounds.play(.unknown)
            return
        }
        let ids = jobDay.add(drafts, now: nowWall)
        save()
        sortWithAsk(ids)
        stage.sounds.play(.captured)
        model.jobDraft = ""
        refreshRows()
        model.newestJobID = ids.last
    }

    // MARK: - Smart jobs

    /// Asks Ollama or Anthropic (whichever Ask uses) what opens each new job and which folder it goes in, for the ones the plain rules could
    /// not place. The job is already on the list (rule 1: nothing waits for the internet); the answer fills
    /// in a second or so later, and only fills what is still empty. Silent either way: he never speaks first,
    /// and a failure (no key, no internet, budget used up) just leaves the job as it was.
    private func sortWithAsk(_ ids: [String]) {
        guard config.jobs.smart else { return }
        let groups = config.jobs.groups
        let asking = Smart.needingHelp(jobDay, ids: ids, groups: groups).filter { !sortingJobIDs.contains($0.id) }
        guard !asking.isEmpty, AskClient.hasKey(for: config.ask) else { return }
        asking.forEach { sortingJobIDs.insert($0.id) }
        let catalog = stage.searchable
        let askConfig = config.ask
        let day = jobDay.day
        Task { @MainActor [weak self] in
            let result: Result<[Smart.Suggestion], Error>
            do {
                result = .success(try await AskClient.sortJobs(asking, catalog: catalog, groups: groups, config: askConfig))
            } catch {
                result = .failure(error)
            }
            guard let self = self else { return }
            asking.forEach { self.sortingJobIDs.remove($0.id) }
            switch result {
            case .failure(let error):
                NSLog("Consigliere: smart jobs did not work: \(AskClient.explain(error))")
            case .success(let suggestions):
                // A new day started while waiting: these ids now belong to other jobs, so leave them.
                guard self.jobDay.day == day, !suggestions.isEmpty else { return }
                for suggestion in suggestions {
                    self.jobDay.fillIn(suggestion.id, starter: suggestion.starter, group: suggestion.group)
                }
                self.save()
                self.refreshRows()
            }
        }
    }

    // MARK: - Folders

    /// Folders he folded, by lower-case name ("" is the no-folder section). Remembered between openings and
    /// restarts; a per-Mac convenience, so it lives in the app's preferences rather than the config.
    private var collapsedFolders: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "jobs.collapsedFolders") ?? []) }
        set { UserDefaults.standard.set(Array(newValue).sorted(), forKey: "jobs.collapsedFolders") }
    }

    func toggleFolder(_ id: String) {
        stage.cancelAutoClose()
        var folded = collapsedFolders
        if folded.contains(id) { folded.remove(id) } else { folded.insert(id) }
        collapsedFolders = folded
        refreshRows()
    }

    func move(_ id: String, to group: String?) {
        stage.cancelAutoClose()
        jobDay.setGroup(id, to: group)
        save()
        refreshRows()
    }

    // MARK: - Ticking off, starting, putting off

    /// A box on the checklist: done (with the explosion), or, if it was done, back on the list.
    func toggle(_ id: String) {
        guard let job = jobDay.job(id) else { return }
        stage.cancelAutoClose()
        if job.status == .done {
            jobDay.reopen(id)
        } else {
            jobDay.finish(id, now: nowWall)
            timer.cancel(ifJob: id)
            model.boom = NotchModel.Boom(rowID: id, serial: (model.boom?.serial ?? 0) + 1)
            stage.sounds.play(.jobDone)
            // He answers the tick, but the list stays where it is: no line screen in the way.
            stage.speak("job_done")
        }
        save()
        refreshRows()
    }

    func delete(_ id: String) {
        stage.cancelAutoClose()
        timer.cancel(ifJob: id)
        _ = jobDay.remove(id)
        save()
        refreshRows()
    }

    /// "by 22:00 · 30 min · opens books".
    func describe(_ job: Job) -> String {
        var parts = [Jobs.describe(job)].filter { !$0.isEmpty }
        if let starter = job.starter, job.status == .open || job.status == .started {
            let shown = stage.searchable.first { $0.name == starter }?.shownName ?? starter
            parts.append("opens \(shown)")
        }
        return parts.joined(separator: " · ")
    }

    /// "done read". On its own: the one job that was started, if there is only one.
    func doneCommand(_ argument: String?) {
        roll()
        let words = (argument ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let started = jobDay.jobs.filter { $0.status == .started }
        let job = words.isEmpty ? (started.count == 1 ? started.first : nil) : jobDay.find(words)
        guard let found = job else {
            if words.isEmpty {
                show()
            } else {
                stage.refuse("No job called that on the books.", hold: 2.6)
            }
            return
        }
        finish(found.id)
    }

    /// "start it": the starter opens first (rule 1), then the timer for the job's length, then the line.
    func start(_ id: String) {
        roll()
        guard let job = jobDay.job(id) else { return }
        let entry = job.starter.flatMap { name in stage.searchable.first { $0.name == name } }
        let plan = entry.flatMap { entry in
            ActionPlan.make(from: Decision(mode: .open, results: [Hit(entry: entry, band: .exact, quality: 1, usage: 0)],
                                           query: nil, confident: true))
        }
        if let plan = plan {
            Opener.run(plan, config: config)
            stage.count(plan.entryName)
        }
        jobDay.start(id, now: nowWall)
        save()
        if let minutes = job.minutes { timer.begin(seconds: minutes * 60, job: id) }

        if plan == nil {
            // Nothing opens this job yet. Open the box and ask: whatever he opens next becomes its starter,
            // and the first word of the job is remembered, so "read" opens it every day after.
            openBox()
            model.inputHint = "what opens “\(job.title)”?"
            pendingBindJobID = id
            return
        }
        stage.sounds.play(.saved)
        let text = job.minutes.map { "\(job.title) · \($0) min on the clock" }
        stage.showLine(category: "job_started", target: nil, text: text, hold: 2.6)
    }

    /// Something was just opened from the box. If a job was waiting for a starter, this is it.
    func opened(_ entryName: String) {
        guard let jobID = pendingBindJobID else { return }
        bindStarter(jobID, to: entryName)
    }

    /// Remembers what opens a job, for this job and every later one that starts with the same word.
    private func bindStarter(_ jobID: String, to entryName: String) {
        pendingBindJobID = nil
        model.inputHint = nil
        guard !entryName.isEmpty, let index = jobDay.jobs.firstIndex(where: { $0.id == jobID }),
              let entry = stage.searchable.first(where: { $0.name == entryName }), entry.kind != .tool else { return }
        jobDay.jobs[index].starter = entryName
        save()
        if let word = TextTools.words(jobDay.jobs[index].title).first {
            var updated = config
            updated.jobs.bindings[word] = entryName
            stage.saveConfig(updated)
        }
    }

    func finish(_ id: String) {
        jobDay.finish(id, now: nowWall)
        save()
        timer.cancel(ifJob: id)
        stage.sounds.play(.jobDone)
        stage.showLine(category: "job_done", target: nil, hold: 2.4)
    }

    func later(_ id: String) {
        jobDay.later(id, now: nowWall, settings: config.jobs.settings)
        save()
        stage.showLine(category: "job_later", target: nil, hold: 2.2)
    }

    func skip(_ id: String) {
        jobDay.skip(id)
        save()
        timer.cancel(ifJob: id)
        stage.showLine(category: "job_skipped", target: nil, hold: 2.2)
    }

    /// The timer for a job ran out. He asked to be told, so this one is spoken.
    private func askIfDone(_ job: Job) {
        stage.cancelAutoClose()
        stage.speak("timer_done", always: true)
        let id = job.id
        stage.choose(title: "\(job.title): time's up. done?", options: ["done", "not yet", "skip it"]) { [weak self] index in
            switch index {
            case 0: self?.finish(id)
            case 1: self?.later(id)
            default: self?.skip(id)
            }
        }
        stage.controller.open(takeKeyboard: false)
        stage.closeAfter(30)
    }
}
