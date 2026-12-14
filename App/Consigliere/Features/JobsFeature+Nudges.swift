import AppKit
import ConsigliereCore

/// Jobs, part two: the check (the once-a-day list, and whether he flies out about a job), his card and
/// right-click menu while he is out, "quiet", bedtime, and the diary.
extension JobsFeature {

    // MARK: - The check

    /// Is there a job he should come out about, or is it time for the list to open by itself?
    /// Runs when `scheduleCheck` says something may have changed (JobsFeature.swift), at most 5 minutes apart.
    func check() {
        // Whatever happens below, set the timer for the next look.
        defer { scheduleCheck() }
        roll()
        let now = nowWall
        let held = FocusQuiet.isOn || !config.character.roam || (jobDay.quietUntil.map { now < $0 } ?? false)

        // Adi, 14 Dec 2026: "him make be there always, regardless of a job being active". This replaces his
        // rule of 10 Nov ("if active jobs, keep gengar ON notch, else NO"): the head is always in the menu bar,
        // and an active job is what makes him move. Active means not ticked off and not skipped: a job he started,
        // put off with "later", or that has a time later today still counts. The only time the head is not shown
        // is while he is out playing (`pet`), because then he is already on the screen.
        // Since 6 Dec 2026 the head is a menu bar item, not a wing beside the notch: the wing floated over the
        // menu bar and covered other apps' icons. A menu bar item takes its own place among them.
        // (The head is also refreshed whenever the jobs are saved and whenever he leaves or comes home; this is
        // only a safety net.)
        refreshHead()
        // Checking that the timer beside the notch is really there used to happen here too. It now has its own
        // 30-second watch in NotchController, which runs only while something is beside the notch.

        guard !character.isOut, !character.isCardOpen, !stage.controller.isOpen else { return }
        // Seconds since the last key press or mouse movement. Only how long, never what: no screen is read.
        let anyInput = CGEventType(rawValue: ~0) ?? .mouseMoved
        let idle = Int(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput))

        // Once a day, from jobs.openListAt (10:00), the list opens by itself so the day can be planned. Silent.
        if !config.jobs.openListAt.isEmpty,
           Jobs.shouldOpenList(jobDay, now: now, settings: config.jobs.settings, quiet: FocusQuiet.isOn, idleSeconds: idle) {
            jobDay.markListOpened()
            save()
            show(byItself: true)
            return
        }

        guard !held else { return }
        guard let nudge = Jobs.nextNudge(jobDay, now: now, settings: config.jobs.settings, quiet: false, idleSeconds: idle) else { return }

        outNudge = nudge
        jobDay.appeared(nudge, now: now)
        save()
        // Out he flies. No sound, no voice: rule 4.
        character.flyOut(level: nudge.level)
    }

    // MARK: - While he is out

    /// Someone clicked him: he stops, and his card opens beside him.
    func characterClicked() {
        guard let nudge = outNudge else {
            character.goHome()
            return
        }
        character.hold()
        let shown: (String) -> String = { [weak self] category in
            self?.stage.pickLine(category, frequency: 0)?.text ?? ""
        }
        switch nudge.kind {
        case .sleep:
            character.showCard(line: shown("bedtime"), title: "bed", detail: "the books close when you go", buttons: ["going", "10 more"])
        case .job, .check:
            guard let id = nudge.jobID, let job = jobDay.job(id) else {
                outNudge = nil
                character.goHome()
                return
            }
            let category = nudge.kind == .check ? "job_check" : (job.owedDays > 0 ? "job_owed" : "job_card")
            let buttons = nudge.kind == .check ? ["done", "not yet", "skip it"] : ["start it", "later", "skip today"]
            character.showCard(line: shown(category), title: job.title, detail: describe(job), buttons: buttons)
        }
    }

    func cardButton(_ index: Int) {
        guard let nudge = outNudge else { return }
        outNudge = nil
        // The action first, then he flies home.
        switch nudge.kind {
        case .sleep:
            if index == 0 {
                goToSleep()
            } else {
                jobDay.sleepLater(now: nowWall, minutes: 10)
                save()
                stage.showLine(category: "job_later", target: nil, text: "ten more minutes. i'm counting.", hold: 2.4)
            }
        case .job, .check:
            guard let id = nudge.jobID else { break }
            switch (nudge.kind, index) {
            case (.job, 0): start(id)
            case (.check, 0): finish(id)
            case (_, 1): later(id)
            default: skip(id)
            }
        }
        character.goHome()
    }

    /// A click somewhere else while his card was open: not now. He was noticed, so this is not "ignored".
    func cardDismissed() {
        outNudge = nil
        character.goHome()
    }

    /// Nobody clicked him. Next time he comes out bolder.
    func characterGaveUp() {
        guard let nudge = outNudge else { return }
        outNudge = nil
        jobDay.ignored(nudge)
        save()
    }

    /// His right-click menu while he is out about a job.
    func characterMenu() -> NSMenu {
        let menu = NSMenu()
        if let nudge = outNudge, nudge.kind != .sleep, let id = nudge.jobID {
            menu.addItem(MenuAction("Done") { [weak self] in
                self?.outNudge = nil
                self?.finish(id)
                self?.character.goHome()
            })
            menu.addItem(MenuAction("Not today") { [weak self] in
                self?.outNudge = nil
                self?.skip(id)
                self?.character.goHome()
            })
        }
        menu.addItem(MenuAction("Leave me alone today") { [weak self] in self?.quietForToday() })
        return menu
    }

    /// "quiet": he stays in the notch until the job day ends.
    func quietForToday() {
        let now = nowWall
        let shifted = now - Jobs.rolloverHour * 3_600_000
        let dayStart = shifted - ((shifted % 86_400_000) + 86_400_000) % 86_400_000 + Jobs.rolloverHour * 3_600_000
        jobDay.quietUntil = dayStart + 86_400_000
        save()
        character.closeCard()
        outNudge = nil
        character.goHome()
        stage.showLine(category: "quiet_on", target: nil, hold: 2.2)
    }

    // MARK: - Bedtime and the diary

    /// "going": the day's record goes into the diary, the books close, and he stops asking.
    private func goToSleep() {
        jobDay.closeBooks()
        if let id = CaptureWriter.appendToDiary(noteID: jobDay.diaryNoteID, title: diaryTitle, lines: Jobs.ledger(jobDay)) {
            jobDay.diaryNoteID = id
        }
        save()
        stage.showLine(category: "sleep_going", target: nil, alwaysSpeak: true, hold: 2.6)
    }

    /// "Consigliere diary · 11 Oct 2026": one note per job day.
    private var diaryTitle: String {
        let parse = DateFormatter()
        parse.dateFormat = "yyyy-MM-dd"
        parse.locale = Locale(identifier: "en_US_POSIX")
        let show = DateFormatter()
        show.dateFormat = "d MMM yyyy"
        let date = parse.date(from: jobDay.day).map { show.string(from: $0) } ?? jobDay.day
        return "Consigliere diary · \(date)"
    }

    /// "diary long day, good one" adds a line to today's diary note. "diary" on its own opens it.
    func diary(_ argument: String?) {
        roll()
        let text = (argument ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            stage.close()
            CaptureWriter.showNote(id: jobDay.diaryNoteID)
            return
        }
        guard let id = CaptureWriter.appendToDiary(noteID: jobDay.diaryNoteID, title: diaryTitle,
                                                   lines: "\(Jobs.clockText(nowWall))  \(text)") else {
            stage.refuse("Notes would not take it. Check Privacy, Automation.", hold: 3)
            return
        }
        jobDay.diaryNoteID = id
        save()
        stage.sounds.play(.captured)
        stage.showLine(category: "diary_saved", target: nil, hold: 2.2)
    }
}
