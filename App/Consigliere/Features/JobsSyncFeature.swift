import AppKit
import ConsigliereCore
import EventKit

/// Keeps the day's jobs in Apple Reminders (both ways), a calendar (one way) and Apple Notes (one way).
/// Settings → Jobs → Sync. Everything stays between this Mac and Apple's own apps; iCloud carries it on.
///
/// What to change is decided in ConsigliereCore (`JobSync`, tested against `reference-js/sync.js`). This file
/// only fetches, carries out the operations with EventKit and AppleScript, and hands the changed day back.
///
/// Rule 1: sync never delays an action. A change to the jobs is saved and shown first; the sync runs about a
/// second later. Rule 4: nothing here makes a sound, speaks, or brings him out.
@MainActor
final class JobsSyncFeature {
    let stage: Stage
    var config: Config { stage.config }

    /// Today's jobs, rolled to today first. Set by `JobsFeature`.
    var read: () -> JobDay? = { nil }
    /// Hands back a day the sync changed (a reminder ticked on the phone, an id noted). Set by `JobsFeature`.
    var write: (JobDay) -> Void = { _ in }

    /// One store for all of it. EventKit announces changes per store.
    private let store = EKEventStore()
    private var debounce: Timer?
    private var running = false
    /// A change arrived while a round was running: run once more after it.
    private var again = false
    /// The last note written, so an unchanged list never wakes Notes.
    private var lastNote: (id: String, page: JobSync.NotesPage)?
    /// The settings the last round ran with, to notice when they change.
    private var lastSettings: JobsSyncConfig?
    /// Rounds in a row, started by EventKit rather than by a change here, that still wrote something. A
    /// healthy sync settles after one: our own writes come back as one more announcement, which finds nothing
    /// to do. If it never settles, something disagrees with itself, so stop until the jobs change here.
    private var writesInARow = 0
    private var stalled = false
    private var observer: NSObjectProtocol?

    init(stage: Stage) {
        self.stage = stage
    }

    private var anyOn: Bool {
        let sync = config.jobs.sync
        return sync.reminders || sync.calendarName != nil || sync.notes
    }

    /// At launch: listen for changes made in Reminders or Calendar (here or arriving through iCloud), then run.
    func start() {
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.storeChanged() }
        }
        lastSettings = config.jobs.sync
        changed()
    }

    /// The jobs changed here. Runs about a second later, once, however many changes came in between.
    func changed() {
        writesInARow = 0
        stalled = false
        schedule()
    }

    /// The settings were saved (every change in the window, half a second after it). Runs only if the sync
    /// settings themselves changed.
    func settingsChanged() {
        let now = config.jobs.sync
        guard now != lastSettings else { return }
        lastSettings = now
        changed()
    }

    private func storeChanged() {
        guard !stalled else { return }
        schedule()
    }

    private func schedule() {
        guard anyOn else { return }
        debounce?.invalidate()
        debounce = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: false) { [weak self] _ in
            Task { @MainActor in await self?.run() }
        }
    }

    // MARK: - One round

    private func run() async {
        guard !running else {
            again = true
            return
        }
        running = true
        defer {
            running = false
            if again {
                again = false
                schedule()
            }
        }
        let sync = config.jobs.sync
        var wrote = false

        // Reminders first: a job deleted there takes its calendar event with it in the same round.
        if sync.reminders, let list = await remindersList(named: sync.listName) {
            let fetched = await fetchReminders(in: list)
            // Taken now, after the wait, so nothing done to the jobs meanwhile is lost: from here to `write`
            // everything runs on the main thread without waiting.
            if let before = read() {
                var day = before
                if relinkIfNewList(list, &day) { wrote = true }
                let context = JobSync.Context(now: ReminderParser.wall(from: Date()), today: day.day, fetched: fetched != nil,
                                              catalog: stage.searchable, bindings: config.jobs.bindings, groups: config.jobs.groups)
                let plan = JobSync.reminders(day, fetched ?? [], context: context)
                day = plan.day
                for op in plan.ops {
                    if let result = carryOut(op, in: list) {
                        JobSync.confirm(op, id: result, in: &day)
                        wrote = true
                    }
                }
                if day != before { write(day) }
            }
        }

        if let name = sync.calendarName, let calendar = await calendar(named: name), let before = read() {
            var day = before
            unlinkIfNewCalendar(calendar, &day)
            let plan = JobSync.calendar(day, events(for: day, in: calendar), fetched: true)
            day = plan.day
            for op in plan.ops {
                if let result = carryOut(op, in: calendar) {
                    JobSync.confirm(op, id: result, in: &day)
                    wrote = true
                }
            }
            if day != before { write(day) }
        }

        if sync.notes, let day = read() { writeNote(day) }

        // A round started by EventKit that still wrote: count it (see `writesInARow`).
        writesInARow = wrote ? writesInARow + 1 : 0
        if writesInARow > 5 {
            stalled = true
            NSLog("Consigliere: jobs sync kept writing; paused until the jobs change here")
        }
    }

    // MARK: - Reminders

    private func access(to type: EKEntityType) async -> Bool {
        do {
            if #available(macOS 14.0, *) {
                return type == .reminder ? try await store.requestFullAccessToReminders() : try await store.requestFullAccessToEvents()
            }
            return try await store.requestAccess(to: type)
        } catch {
            NSLog("Consigliere: no access to \(type == .reminder ? "Reminders" : "Calendar"): \(error)")
            return false
        }
    }

    /// The list, found by the identifier remembered from last time, then by name, else made in the account new
    /// reminders go to. Nil without access.
    private func remindersList(named name: String) async -> EKCalendar? {
        guard await access(to: .reminder) else { return nil }
        let lists = store.calendars(for: .reminder)
        if let id = UserDefaults.standard.string(forKey: Self.listKey), let list = lists.first(where: { $0.calendarIdentifier == id }),
           list.title == name {
            return list
        }
        if let list = lists.first(where: { $0.title == name }) { return list }
        guard let source = store.defaultCalendarForNewReminders()?.source else { return nil }
        let list = EKCalendar(for: .reminder, eventStore: store)
        list.title = name
        list.source = source
        do {
            try store.saveCalendar(list, commit: true)
            return list
        } catch {
            NSLog("Consigliere: could not make the \(name) list in Reminders: \(error)")
            return nil
        }
    }

    private static let listKey = "jobs.sync.remindersListID"
    private static let calendarKey = "jobs.sync.calendarID"
    /// Put on every calendar event this app makes, so it only ever finds, changes or deletes its own events.
    private static let eventMark = URL(string: "consigliere://job")

    /// A different list from last time (renamed in Settings, or made again): the old links point at reminders
    /// that are not in this list, and would read as "deleted". Start the links afresh instead; jobs with the
    /// same title as a reminder already there are matched to it by `JobSync`.
    private func relinkIfNewList(_ list: EKCalendar, _ day: inout JobDay) -> Bool {
        let previous = UserDefaults.standard.string(forKey: Self.listKey)
        UserDefaults.standard.set(list.calendarIdentifier, forKey: Self.listKey)
        guard let previous = previous, previous != list.calendarIdentifier else { return false }
        for index in day.jobs.indices {
            day.jobs[index].reminderID = nil
            day.jobs[index].reminderSeen = nil
        }
        day.droppedReminders = []
        return true
    }

    /// The unfinished reminders in the list and the ones finished in the last week (so a job ticked on the phone
    /// is seen as ticked, not as deleted). Nil if the fetch failed.
    private func fetchReminders(in list: EKCalendar) async -> [JobSync.Reminder]? {
        let open = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: [list])
        let done = store.predicateForCompletedReminders(withCompletionDateStarting: Date().addingTimeInterval(-7 * 86_400),
                                                        ending: nil, calendars: [list])
        guard let first = await fetch(open), let second = await fetch(done) else { return nil }
        var seen = Set<String>()
        // Oldest first, so new reminders become jobs in the order they were made.
        return (first + second).filter { seen.insert($0.reminder.id).inserted }
            .sorted { $0.created < $1.created }
            .map(\.reminder)
    }

    private struct Fetched: Sendable {
        let reminder: JobSync.Reminder
        let created: Date
    }

    private func fetch(_ predicate: NSPredicate) async -> [Fetched]? {
        await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                // EventKit answers on its own thread; plain values cross back to the main one.
                continuation.resume(returning: reminders?.map { Fetched(reminder: Self.plain($0), created: $0.creationDate ?? .distantPast) })
            }
        }
    }

    /// A reminder as the brain reads it: its date as the words on it ("2026-10-11", 21:00 as 1260 minutes).
    nonisolated private static func plain(_ reminder: EKReminder) -> JobSync.Reminder {
        var dueDay: String?
        var dueMin: Int?
        if let due = reminder.dueDateComponents, let year = due.year, let month = due.month, let day = due.day {
            dueDay = String(format: "%04d-%02d-%02d", year, month, day)
            if let hour = due.hour { dueMin = hour * 60 + (due.minute ?? 0) }
        }
        return JobSync.Reminder(id: reminder.calendarItemIdentifier, title: reminder.title ?? "", done: reminder.isCompleted,
                                completedAt: reminder.completionDate.map { ReminderParser.wall(from: $0) },
                                dueDay: dueDay, dueMin: dueMin)
    }

    /// Does one operation. Returns the reminder's identifier when it worked (the new one for a create), nil if not.
    private func carryOut(_ op: JobSync.ReminderOp, in list: EKCalendar) -> String? {
        let reminder: EKReminder
        switch op.op {
        case .create:
            reminder = EKReminder(eventStore: store)
            reminder.calendar = list
            reminder.notes = op.notes
        case .update, .delete:
            guard let id = op.reminderID, let found = store.calendarItem(withIdentifier: id) as? EKReminder else { return nil }
            reminder = found
        }
        do {
            if op.op == .delete {
                try store.remove(reminder, commit: true)
                return reminder.calendarItemIdentifier
            }
            reminder.title = op.title ?? ""
            reminder.dueDateComponents = Self.components(day: op.dueDay, minute: op.dueMin)
            if reminder.isCompleted != (op.done ?? false) { reminder.isCompleted = op.done ?? false }
            if op.op == .update, let line = op.notes, !(reminder.notes ?? "").contains(line) {
                reminder.notes = [reminder.notes, line].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
            }
            try store.save(reminder, commit: true)
            return reminder.calendarItemIdentifier
        } catch {
            NSLog("Consigliere: Reminders would not take a job: \(error)")
            return nil
        }
    }

    /// "2026-10-11" and 1260 as the date parts a reminder keeps. No time zone, so the reminder stays at 21:00
    /// wherever the Mac travels, the way jobs' times do. No alarm either: the phone is not made to buzz.
    private static func components(day: String?, minute: Int?) -> DateComponents? {
        guard let day = day else { return nil }
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var due = DateComponents(calendar: Calendar.current, year: parts[0], month: parts[1], day: parts[2])
        if let minute = minute {
            due.hour = minute / 60
            due.minute = minute % 60
        }
        return due
    }

    // MARK: - Calendar

    /// The calendar with this title that can be written to, or nil (no access, or not there).
    private func calendar(named name: String) async -> EKCalendar? {
        guard await access(to: .event) else { return nil }
        return store.calendars(for: .event).first { $0.title == name && $0.allowsContentModifications }
    }

    /// Another calendar chosen since last time: forget the old events (they stay where they are) and make new ones.
    private func unlinkIfNewCalendar(_ calendar: EKCalendar, _ day: inout JobDay) {
        let previous = UserDefaults.standard.string(forKey: Self.calendarKey)
        UserDefaults.standard.set(calendar.calendarIdentifier, forKey: Self.calendarKey)
        guard let previous = previous, previous != calendar.calendarIdentifier else { return }
        for index in day.jobs.indices { day.jobs[index].eventID = nil }
        day.droppedEvents = []
    }

    /// Every job's own event, found by its identifier, and the calendar's events from today on (so an event made
    /// but never noted is found instead of made twice).
    private func events(for day: JobDay, in calendar: EKCalendar) -> [JobSync.Event] {
        var found = [EKEvent]()
        for id in day.jobs.compactMap(\.eventID) + day.droppedEvents {
            if let event = store.event(withIdentifier: id) { found.append(event) }
        }
        let start = Calendar.current.startOfDay(for: Date())
        let predicate = store.predicateForEvents(withStart: start, end: start.addingTimeInterval(3 * 86_400), calendars: [calendar])
        // Only events this app made (they carry its mark). Without this, a job called "standup" at 10:00 could
        // claim the person's own 10:00 standup meeting, and deleting the job would then delete their meeting.
        found += store.events(matching: predicate).filter { $0.url == Self.eventMark }
        var seen = Set<String>()
        return found.compactMap { event -> JobSync.Event? in
            guard !event.isAllDay, let id = event.eventIdentifier, seen.insert(id).inserted else { return nil }
            let minutes = Int((event.endDate.timeIntervalSince(event.startDate) / 60).rounded())
            return JobSync.Event(id: id, title: event.title ?? "", startWall: ReminderParser.wall(from: event.startDate), minutes: minutes)
        }
    }

    private func carryOut(_ op: JobSync.EventOp, in calendar: EKCalendar) -> String? {
        let event: EKEvent
        if op.op == .create {
            event = EKEvent(eventStore: store)
            event.calendar = calendar
            event.url = Self.eventMark
        } else {
            guard let id = op.eventID, let found = store.event(withIdentifier: id) else { return nil }
            event = found
        }
        do {
            if op.op == .delete {
                try store.remove(event, span: .thisEvent, commit: true)
                return op.eventID
            }
            event.title = op.title ?? ""
            let start = ReminderParser.date(fromWall: op.startWall ?? 0)
            event.startDate = start
            event.endDate = start.addingTimeInterval(Double((op.minutes ?? JobSync.defaultEventMinutes) * 60))
            try store.save(event, span: .thisEvent, commit: true)
            return event.eventIdentifier
        } catch {
            NSLog("Consigliere: the calendar would not take a job: \(error)")
            return nil
        }
    }

    // MARK: - Notes

    /// Rewrites the day's note when the list changed. A new job day gets a new note (its `jobsNoteID` starts empty).
    private func writeNote(_ day: JobDay) {
        let page = JobSync.notesPage(day, groups: config.jobs.groups)
        if let last = lastNote, last.id == day.jobsNoteID, last.page == page { return }
        guard let id = CaptureWriter.writeJobsNote(noteID: day.jobsNoteID, page: page) else { return }
        lastNote = (id, page)
        if id != day.jobsNoteID, var changed = read() {
            changed.jobsNoteID = id
            write(changed)
        }
    }

    // MARK: - For Settings

    /// The titles of the calendars jobs can be written to, for the picker in Settings. Nil until Calendar access
    /// is allowed; asking for it is what `askForCalendars` does.
    static func writableCalendars() -> [String]? {
        let status = EKEventStore.authorizationStatus(for: .event)
        guard Self.hasFullAccess(status) else { return nil }
        var seen = Set<String>()
        return EKEventStore().calendars(for: .event).filter(\.allowsContentModifications).map(\.title)
            .filter { seen.insert($0).inserted }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private static func hasFullAccess(_ status: EKAuthorizationStatus) -> Bool {
        if #available(macOS 14.0, *) { return status == .fullAccess }
        return status == .authorized
    }

    /// Asks macOS for Calendar access (shows its own prompt the first time). Calls back on the main thread.
    static func askForCalendars(_ then: @escaping @MainActor ([String]?) -> Void) {
        let store = EKEventStore()
        let done: @Sendable (Bool, Error?) -> Void = { _, _ in
            Task { @MainActor in then(writableCalendars()) }
        }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents(completion: done)
        } else {
            store.requestAccess(to: .event, completion: done)
        }
    }
}
