import AppKit
import ConsigliereCore

/// Everything about keeping things: the stash (drop on the notch, save the page, click to get one back),
/// bookmarks that remember where he stopped, notes, reminders, and the glance that lists them.
/// (The diary is part of `JobsFeature`: its note belongs to the job day.)
@MainActor
final class CaptureFeature {
    private let stage: Stage
    private var model: NotchModel { stage.model }
    private var config: Config { stage.config }

    private var stash: Stash
    private var captureLog: CaptureLog
    /// What the glance is showing ("note" or "reminder"), and the things behind its rows.
    private var glanceKind = ""
    private var glanceNotes: [CaptureEntry] = []
    private var glanceReminders: [CaptureWriter.Upcoming] = []

    init(stage: Stage) {
        self.stage = stage
        let stashLoaded = StashStore.load()
        stash = stashLoaded.stash
        if let problem = stashLoaded.problem { NSLog("Consigliere: stash problem: \(problem)") }
        captureLog = CaptureLogStore.load()
    }

    // MARK: - The stash

    func persistStash() {
        do {
            try StashStore.save(stash)
        } catch {
            NSLog("Consigliere: could not save the stash: \(error)")
        }
        PhoneStore.push(stash)
    }

    /// A click on the notch, or "another".
    func pull(another: Bool = false, fromBox: Bool = false) {
        if stage.controller.isOpen && !another && !fromBox { return }   // a click while something is showing does nothing
        stage.cancelAutoClose()
        PhoneStore.pull(into: &stash)
        let now = SystemClock.nowMs()
        let rng: () -> Double = { Double.random(in: 0..<1) }
        let item = another ? stash.another(now: now, rng: rng) : stash.serve(now: now, rng: rng)
        persistStash()

        guard let item = item else {
            stage.showLine(category: "empty_stash", target: nil)
            return
        }

        Opener.open(item, config: config)                // first
        stage.sounds.play(another ? .another : .pulled)

        let days = max(0, (now - item.savedAt) / Stash.dayMs)
        model.pullTitle = item.title?.isEmpty == false ? (item.title ?? item.payload) : item.payload
        model.pullDetail = days == 0 ? "saved today" : (days == 1 ? "saved yesterday" : "saved \(days) days ago")
        model.screen = .pull
        if !stage.controller.isOpen { stage.controller.open(takeKeyboard: false) }

        stage.speak(another ? "another" : "pulled")
        stage.closeAfter(6)
    }

    private func save(payload: String, kind: String, title: String?, source: String) {
        stash.add(payload: payload, kind: kind, title: title, source: source, now: SystemClock.nowMs())
        persistStash()
        stage.sounds.play(.saved)
        stage.showLine(category: "saved", target: nil)
    }

    func saveFrontTab() {
        guard let tab = TabGrabber.frontTab() else {
            stage.refuse("No page in front to save.")
            return
        }
        save(payload: tab.url, kind: "url", title: tab.title, source: "hotkey")
    }

    func handleDrop(_ things: [DroppedThing]) {
        for thing in things {
            switch thing {
            case .link(let url):
                stash.add(payload: url.absoluteString, kind: "url", source: "drop", now: SystemClock.nowMs())
            case .text(let text):
                stash.add(payload: text, kind: "text", source: "drop", now: SystemClock.nowMs())
            case .file(let url):
                stash.add(payload: url.path, kind: "file", title: url.lastPathComponent, source: "drop", now: SystemClock.nowMs())
            case .image(let image):
                if let path = CaptureFeature.keep(image) {
                    stash.add(payload: path, kind: "image", title: "An image you saved", source: "drop", now: SystemClock.nowMs())
                }
            }
        }
        persistStash()
        stage.sounds.play(.saved)
        stage.showLine(category: "saved", target: nil)
    }

    /// A dropped image has no file of its own, so it is written into ~/.consigliere/images.
    private static func keep(_ image: NSImage) -> String? {
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return nil }
        let folder = ConsiglierePaths.configDirectory.appendingPathComponent("images", isDirectory: true)
        let file = folder.appendingPathComponent("\(UUID().uuidString).png")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try png.write(to: file)
            return file.path
        } catch {
            return nil
        }
    }

    // MARK: - Bookmarks that remember where he stopped

    func markMyPlace() {
        guard let tab = TabGrabber.frontTab() else {
            stage.refuse("No page in front to mark.")
            return
        }
        switch LivingBookmarks.find(for: tab.url, in: config.catalog) {
        case .update(let entry):
            moveBookmark(entry.name, to: tab.url)
        case .ambiguous(let entries):
            // Two living bookmarks fit this page: ask which one he is reading.
            stage.choose(title: "Which one are you reading?", options: entries.map { $0.shownName }) { [weak self] index in
                guard entries.indices.contains(index) else { return }
                self?.moveBookmark(entries[index].name, to: tab.url)
            }
            stage.cancelAutoClose()
            stage.controller.open(takeKeyboard: false)
        case .noMatch:
            stage.refuse("Nothing here remembers its place yet.", hold: 2.6)
        }
    }

    private func moveBookmark(_ name: String, to url: String) {
        var updated = config
        updated.catalog = LivingBookmarks.move(name, to: url, in: config.catalog)
        stage.saveConfig(updated)
        stage.sounds.play(.bookmarkMoved)
        stage.showLine(category: "bookmark_moved", target: nil)
    }

    // MARK: - Notes and reminders

    /// "note buy strings" makes an Apple Note; "note" on its own shows the notes made here.
    func note(_ argument: String?, entry: String) {
        let text = (argument ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            showNotesGlance()
            return
        }
        let noteID = CaptureWriter.makeNote(text)
        let ok = noteID != nil
        if ok {
            captureLog.add(kind: "note", text: text, now: SystemClock.nowMs(), externalID: noteID)
            CaptureLogStore.save(captureLog)
        }
        stage.sounds.play(ok ? .captured : .unknown)
        stage.showLine(category: "open_tool", target: entry, text: ok ? "Note: \(text)" : "Notes would not take it. Check Privacy, Automation.", hold: 3)
    }

    /// "remind me to call mom tomorrow at 5" makes an Apple Reminder; "reminder" on its own shows what is coming up.
    func reminder(_ argument: String?, entry: String) {
        let text = (argument ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            showRemindersGlance()
            return
        }
        let nowWall = ReminderParser.wall(from: Date())
        let parsed = ReminderParser.parse(text, nowWall: nowWall)
        let due = parsed.dueWall.map { ReminderParser.date(fromWall: $0) }
        let said = ReminderParser.describe(dueWall: parsed.dueWall, nowWall: nowWall)

        // Show what was understood straight away; the save itself takes a moment.
        stage.sounds.play(.captured)
        stage.showLine(category: "open_tool", target: entry, text: "\(parsed.title)  ·  \(said)", hold: 3.2)
        let logID = captureLog.add(kind: "reminder", text: parsed.title,
                                   dueMs: due.map { Int(($0.timeIntervalSince1970 * 1000).rounded()) }, now: SystemClock.nowMs())
        CaptureLogStore.save(captureLog)
        CaptureWriter.makeReminder(title: parsed.title, due: due) { [weak self] identifier in
            guard let self = self else { return }
            guard let identifier = identifier else {
                self.stage.refuse("Reminders would not take it. Check Privacy, Reminders.", hold: 3.5)
                return
            }
            self.captureLog.setExternalID(identifier, for: logID)
            CaptureLogStore.save(self.captureLog)
        }
    }

    // MARK: - The glance: recent notes and upcoming reminders

    private static let shortDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.doesRelativeDateFormatting = true
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()

    private func openGlance(title: String, empty: String, buttons: [String]) {
        stage.cancelAutoClose()
        model.glanceTitle = title
        model.glanceEmpty = empty
        model.glanceButtons = buttons
        model.glanceItems = []
        model.screen = .glance
        if !stage.controller.isOpen { stage.controller.open(takeKeyboard: false) }
        stage.closeAfter(10)
    }

    private func showNotesGlance() {
        glanceKind = "note"
        glanceNotes = captureLog.recent("note", limit: 6)
        openGlance(title: "Notes you made here", empty: "Nothing yet. Type note, then what to remember.", buttons: ["New note", "Open Notes"])
        let now = Date()
        model.glanceItems = glanceNotes.enumerated().map { index, note in
            let made = Date(timeIntervalSince1970: Double(note.createdAt) / 1000)
            let detail = Calendar.current.isDate(made, inSameDayAs: now) ? "today" : CaptureFeature.shortDate.string(from: made)
            return NotchModel.GlanceItem(id: index, title: note.text, detail: detail, done: nil)
        }
    }

    private func showRemindersGlance() {
        glanceKind = "reminder"
        glanceReminders = []
        openGlance(title: "Coming up", empty: "Looking…", buttons: ["Open Reminders"])
        CaptureWriter.upcomingReminders(limit: 6) { [weak self] items in
            guard let self = self, self.model.screen == .glance, self.glanceKind == "reminder" else { return }
            guard let items = items else {
                self.model.glanceEmpty = "I am not allowed to read Reminders. System Settings, Privacy, Reminders."
                return
            }
            self.glanceReminders = items
            self.model.glanceEmpty = "Nothing coming up. Type remind me to…"
            self.model.glanceItems = items.enumerated().map { index, item in
                let detail = item.due.map { CaptureFeature.shortDate.string(from: $0) } ?? "no time"
                return NotchModel.GlanceItem(id: index, title: item.title, detail: detail, done: false)
            }
        }
    }

    func openGlanceItem(_ index: Int) {
        if glanceKind == "note", glanceNotes.indices.contains(index) {
            stage.close()
            CaptureWriter.showNote(id: glanceNotes[index].externalID)
        } else if glanceKind == "reminder" {
            stage.close()
            CaptureWriter.openReminders()
        }
    }

    func tickGlanceItem(_ index: Int) {
        guard glanceKind == "reminder", glanceReminders.indices.contains(index),
              model.glanceItems.indices.contains(index) else { return }
        let done = !(model.glanceItems[index].done ?? false)
        stage.closeAfter(10)
        CaptureWriter.setDone(glanceReminders[index].identifier, done: done) { [weak self] ok in
            guard let self = self, ok, self.model.glanceItems.indices.contains(index) else { return }
            self.model.glanceItems[index].done = done
            if done {
                self.stage.sounds.play(.saved)
                self.stage.speak("ticked")
            }
        }
    }

    func glanceButton(_ index: Int) {
        stage.close()
        if glanceKind == "note" {
            if index == 0 { _ = CaptureWriter.openFreshNote() } else { CaptureWriter.showNote(id: nil) }
        } else {
            CaptureWriter.openReminders()
        }
    }
}
