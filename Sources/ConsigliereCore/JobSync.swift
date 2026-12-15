import Foundation

/// What a reminder and a job share: its title, its date (and time), and whether it is ticked.
/// A job keeps one of these as `reminderSeen`: what its reminder said the last time both sides agreed.
public struct ReminderState: Codable, Equatable, Sendable {
    public var title: String
    /// "2026-10-11", or nil for a reminder with no date.
    public var dueDay: String?
    /// Minutes past midnight on `dueDay`, or nil for a date with no time.
    public var dueMin: Int?
    public var done: Bool

    public init(title: String, dueDay: String?, dueMin: Int?, done: Bool) {
        self.title = title
        self.dueDay = dueDay
        self.dueMin = dueMin
        self.done = done
    }
}

/// Keeping the day's jobs in step with Apple Reminders (both ways), a calendar (one way) and a note in Apple
/// Notes (one way). Pure logic: the app fetches, calls these, and carries out the operations they return with
/// EventKit and AppleScript (App/Consigliere/Features/JobsSyncFeature.swift).
/// Ported from `reference-js/sync.js`; `fixtures/sync.json` keeps the two in step.
///
/// How the two sides agree. Each linked job keeps `reminderSeen`. On every sync:
///  - a field where the reminder differs from `reminderSeen` was changed in Reminders: the job takes it;
///  - otherwise, a field where the job differs from what the reminder says was changed here: an `update`
///    operation sends it to Reminders.
/// It is the idea behind a three-way merge in git, with `reminderSeen` as the common ancestor. It needs no
/// clocks, so a Mac and an iPhone whose clocks disagree cannot confuse it.
public enum JobSync {
    static let minute = 60_000
    static let day = 86_400_000
    /// How long a calendar event lasts when the job has no length.
    public static let defaultEventMinutes = 30

    // MARK: - Reminders

    /// One reminder in the list, as the app reads it off EventKit.
    public struct Reminder: Codable, Equatable, Sendable {
        public var id: String
        public var title: String
        public var done: Bool
        /// When it was ticked, as a wall time.
        public var completedAt: Int?
        public var dueDay: String?
        public var dueMin: Int?

        public init(id: String, title: String, done: Bool = false, completedAt: Int? = nil, dueDay: String? = nil, dueMin: Int? = nil) {
            self.id = id
            self.title = title
            self.done = done
            self.completedAt = completedAt
            self.dueDay = dueDay
            self.dueMin = dueMin
        }

        /// A time without a date means nothing, so it is dropped.
        var state: ReminderState {
            return ReminderState(title: title, dueDay: dueDay, dueMin: dueDay == nil ? nil : dueMin, done: done)
        }
    }

    /// Something to do in Reminders. `create` and `update` carry the whole state the reminder should have.
    public struct ReminderOp: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable { case create, update, delete }
        public var op: Kind
        public var jobID: String?
        public var reminderID: String?
        public var title: String?
        public var dueDay: String?
        public var dueMin: Int?
        public var done: Bool?
        /// A line for the reminder's notes: "30 min" when made, "skipped" when skipped. Nil: leave the notes.
        public var notes: String?

        init(_ op: Kind, jobID: String?, reminderID: String?, state: ReminderState?, notes: String?) {
            self.op = op
            self.jobID = jobID
            self.reminderID = reminderID
            title = state?.title
            dueDay = state?.dueDay
            dueMin = state?.dueMin
            done = state?.done
            self.notes = notes
        }

        /// The state this operation leaves the reminder in.
        public var state: ReminderState {
            return ReminderState(title: title ?? "", dueDay: dueDay, dueMin: dueMin, done: done ?? false)
        }
    }

    /// What a sync needs besides the day and the list.
    public struct Context: Sendable {
        public var now: Int
        /// Today's job day, `Jobs.dayKey(now)`.
        public var today: String
        /// The app has access, the list exists, and the fetch came back. When false, nothing at all happens:
        /// an empty answer from a failed fetch would look like "every reminder was deleted".
        public var fetched: Bool
        public var catalog: [CatalogEntry]
        public var bindings: [String: String]
        public var groups: [String]

        public init(now: Int, today: String, fetched: Bool, catalog: [CatalogEntry] = [], bindings: [String: String] = [:],
                    groups: [String] = []) {
            self.now = now
            self.today = today
            self.fetched = fetched
            self.catalog = catalog
            self.bindings = bindings
            self.groups = groups
        }
    }

    /// One round of keeping the jobs and a Reminders list in step. `reminders` is every reminder in the list
    /// (the app fetches the unfinished ones and those finished in the last few days). Returns the new day and
    /// what to do in Reminders; after doing each, the app calls `confirm`.
    public static func reminders(_ input: JobDay, _ reminders: [Reminder], context: Context) -> (day: JobDay, ops: [ReminderOp]) {
        var out = input
        guard context.fetched else { return (out, []) }
        let today = context.today
        let now = context.now

        var byID = [String: Reminder]()
        for r in reminders { byID[r.id] = r }
        // A reminder is "claimed" once a job owns it, so no two jobs share one and no claimed one becomes a new job.
        // One whose job was deleted here is on its way out: never relinked, never turned back into a job.
        var claimed = Set(out.droppedReminders)
        let linked = out.jobs.filter { $0.reminderID != nil }
        let found = linked.filter { byID[$0.reminderID ?? ""] != nil }
        for job in found { claimed.insert(job.reminderID ?? "") }
        // Every linked reminder gone at once looks like a list that was emptied, replaced or reset (or a sync that
        // lost its identifiers), not like someone deleting reminders one by one. Then no job is deleted.
        let listLooksReset = linked.count >= 2 && found.isEmpty

        func sameTitle(_ title: String, _ test: (Reminder) -> Bool) -> Reminder? {
            let key = TextTools.normalize(title)
            return reminders.first { !claimed.contains($0.id) && TextTools.normalize($0.title) == key && test($0) }
        }

        // 1. Jobs whose reminder is missing from the list.
        var kept = [Job]()
        for var job in out.jobs {
            if let id = job.reminderID, byID[id] == nil {
                // Reminders sometimes hands out new identifiers after a full iCloud sync. The same title, in the
                // same state, unclaimed, is the same reminder under a new name.
                if let twin = sameTitle(job.title, { $0.done == !job.isLive }) {
                    job.reminderID = twin.id
                    claimed.insert(twin.id)
                } else if job.isLive && !listLooksReset {
                    // Deleted in Reminders: gone from the list here too. Its calendar event goes with it.
                    if let event = job.eventID { out.droppedEvents.append(event) }
                    continue
                } else {
                    // Finished jobs are history and stay; after a reset, the live ones are made again below.
                    job.reminderID = nil
                    job.reminderSeen = nil
                }
            }
            kept.append(job)
        }
        out.jobs = kept

        // 2. Linked jobs take what was changed in Reminders.
        kept = []
        for var job in out.jobs {
            guard let id = job.reminderID, let r = byID[id] else {
                kept.append(job)
                continue
            }
            let current = r.state
            let seen = job.reminderSeen ?? current
            job.reminderSeen = current
            if current.title != seen.title, !current.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                job.title = current.title
            }
            if current.done != seen.done {
                if current.done && job.isLive {
                    job.status = .done
                    job.doneAt = r.completedAt ?? now
                    job.ignored = 0
                    job.snoozedUntil = nil
                } else if !current.done && !job.isLive {
                    // Unticked in Reminders after it was ticked here: back on the list.
                    job.status = .open
                    job.doneAt = nil
                    job.startedAt = nil
                    job.ignored = 0
                    job.snoozedUntil = nil
                }
            }
            if (current.dueDay != seen.dueDay || current.dueMin != seen.dueMin) && job.isLive {
                if current.dueDay == nil || dueIsToday(current, today: today) {
                    job.dueWall = dueWall(of: current)
                } else {
                    // Moved to another day in Reminders: it leaves today's list, and comes back as a new job then.
                    if let event = job.eventID { out.droppedEvents.append(event) }
                    continue
                }
            }
            kept.append(job)
        }
        out.jobs = kept

        // 3. Jobs with no reminder take an unclaimed one with the same title, due today or undated, instead of
        //    making a second one. This is what stops duplicates after a crash between "made it" and "noted its id".
        for index in out.jobs.indices where out.jobs[index].reminderID == nil && out.jobs[index].isLive {
            guard let twin = sameTitle(out.jobs[index].title, { r in
                let s = r.state
                return !s.done && (s.dueDay == nil || dueIsToday(s, today: today))
            }) else { continue }
            out.jobs[index].reminderID = twin.id
            out.jobs[index].reminderSeen = twin.state
            claimed.insert(twin.id)
            // The two are the same job: his spelling in Reminders stays, and a time the reminder has fills a job
            // that has none.
            out.jobs[index].title = twin.title
            if out.jobs[index].dueWall == nil { out.jobs[index].dueWall = dueWall(of: twin.state) }
        }

        // 4. New reminders, unfinished and due today or undated, become jobs. The title goes through the same
        //    reading as typed jobs, so "read 30 min by 10pm" is read 30 minutes, by 22:00.
        for r in reminders {
            let state = r.state
            if claimed.contains(r.id) || state.done { continue }
            if state.dueDay != nil && !dueIsToday(state, today: today) { continue }   // another day: left alone
            let drafts = Jobs.parse(state.title, nowWall: now, catalog: context.catalog, bindings: context.bindings, groups: context.groups)
            // A comma in a reminder is part of its title ("milk, eggs"), not two jobs.
            let title = state.title.trimmingCharacters(in: .whitespacesAndNewlines)
            var draft = drafts.count == 1 ? drafts[0]
                : JobDraft(title: title, starter: Jobs.bindStarter(title, catalog: context.catalog, bindings: context.bindings))
            if draft.title.isEmpty { continue }
            if let own = dueWall(of: state) { draft.dueWall = own }
            out.jobs.append(Job(id: "j\(out.nextID)", title: draft.title, starter: draft.starter, group: draft.group,
                                minutes: draft.minutes, dueWall: draft.dueWall, addedAt: now,
                                reminderID: r.id, reminderSeen: state))
            out.nextID += 1
            claimed.insert(r.id)
        }

        // 5. What goes to Reminders.
        var ops = [ReminderOp]()
        for id in out.droppedReminders where byID[id] != nil {
            ops.append(ReminderOp(.delete, jobID: nil, reminderID: id, state: nil, notes: nil))
        }
        // One already gone from Reminders needs nothing more.
        out.droppedReminders = out.droppedReminders.filter { byID[$0] != nil }
        for job in out.jobs {
            guard let id = job.reminderID, let seen = job.reminderSeen else {
                if job.isLive {
                    ops.append(ReminderOp(.create, jobID: job.id, reminderID: nil, state: wanted(job, seen: nil, today: today),
                                          notes: job.minutes.map { "\($0) min" }))
                }
                continue
            }
            let want = wanted(job, seen: seen, today: today)
            if want == seen { continue }
            let notes = job.status == .skipped && !seen.done ? "skipped" : nil
            ops.append(ReminderOp(.update, jobID: job.id, reminderID: id, state: want, notes: notes))
        }
        return (out, ops)
    }

    /// An operation was carried out. `id` is the new reminder's identifier for a create (nil if it failed).
    /// Only now does the job remember the reminder: if the app failed half way, the next sync tries again.
    public static func confirm(_ op: ReminderOp, id: String?, in day: inout JobDay) {
        let index = op.jobID.flatMap { jobID in day.jobs.firstIndex { $0.id == jobID } }
        switch op.op {
        case .create:
            guard let index = index, let id = id else { return }
            day.jobs[index].reminderID = id
            day.jobs[index].reminderSeen = op.state
        case .update:
            guard let index = index, day.jobs[index].reminderID == op.reminderID else { return }
            day.jobs[index].reminderSeen = op.state
        case .delete:
            day.droppedReminders.removeAll { $0 == op.reminderID }
        }
    }

    /// What the job wants its reminder to say. A job that is done or skipped only asks for the tick: its title
    /// and date stay as the reminder has them (it is history). A job with no time keeps a reminder dated today
    /// with no time as it is, since that says the same thing; otherwise it asks for no date at all.
    static func wanted(_ job: Job, seen: ReminderState?, today: String) -> ReminderState {
        if !job.isLive {
            return ReminderState(title: job.title, dueDay: seen?.dueDay, dueMin: seen?.dueMin, done: true)
        }
        guard let due = job.dueWall else {
            let keepDate = seen.map { $0.dueMin == nil && $0.dueDay == today } ?? false
            return ReminderState(title: job.title, dueDay: keepDate ? today : nil, dueMin: nil, done: false)
        }
        return ReminderState(title: job.title, dueDay: dateOfWall(due), dueMin: Jobs.wallMinutes(due), done: false)
    }

    /// Is this date today's job day? A time counts by the 04:00 rule (00:30 on the 12th is still the 11th);
    /// a date with no time counts only when it is today's date.
    static func dueIsToday(_ state: ReminderState, today: String) -> Bool {
        guard let dueDay = state.dueDay, let start = dayStartWall(dueDay) else { return false }
        guard let minutes = state.dueMin else { return dueDay == today }
        return Jobs.dayKey(start + minutes * minute) == today
    }

    static func dueWall(of state: ReminderState) -> Int? {
        guard let dueDay = state.dueDay, let minutes = state.dueMin, let start = dayStartWall(dueDay) else { return nil }
        return start + minutes * minute
    }

    // MARK: - Dates

    private static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        return calendar
    }

    /// "2026-10-11" at midnight, as a wall time.
    public static func dayStartWall(_ key: String) -> Int? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let date = utc.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
        return Int((date.timeIntervalSince1970 * 1000).rounded())
    }

    /// The calendar date of a wall time: "2026-10-12" for 00:30 on the 12th, even though its job day is the 11th.
    public static func dateOfWall(_ wall: Int) -> String {
        let date = Date(timeIntervalSince1970: Double(wall) / 1000)
        let p = utc.dateComponents([.year, .month, .day], from: date)
        let two: (Int) -> String = { $0 < 10 ? "0\($0)" : "\($0)" }
        return "\(p.year ?? 1970)-\(two(p.month ?? 1))-\(two(p.day ?? 1))"
    }

    // MARK: - Calendar

    /// One event the app found: every job's own event by its identifier, plus the calendar's events from today on.
    public struct Event: Codable, Equatable, Sendable {
        public var id: String
        public var title: String
        public var startWall: Int
        public var minutes: Int

        public init(id: String, title: String, startWall: Int, minutes: Int) {
            self.id = id
            self.title = title
            self.startWall = startWall
            self.minutes = minutes
        }
    }

    public struct EventOp: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable { case create, update, delete }
        public var op: Kind
        public var jobID: String?
        public var eventID: String?
        public var title: String?
        public var startWall: Int?
        public var minutes: Int?

        init(_ op: Kind, jobID: String?, eventID: String?, want: Event? = nil) {
            self.op = op
            self.jobID = jobID
            self.eventID = eventID
            title = want?.title
            startWall = want?.startWall
            minutes = want?.minutes
        }
    }

    /// One way: a live job with a time gets an event at that time, lasting its minutes (or 30). Updated when the
    /// title, time or length changes; deleted when the job loses its time or is deleted here. A done or skipped
    /// job's event is left alone, as history. `fetched` false: nothing happens.
    public static func calendar(_ input: JobDay, _ events: [Event], fetched: Bool) -> (day: JobDay, ops: [EventOp]) {
        var out = input
        guard fetched else { return (out, []) }
        var byID = [String: Event]()
        for e in events { byID[e.id] = e }
        var claimed = Set(out.droppedEvents)
        for job in out.jobs { if let id = job.eventID, byID[id] != nil { claimed.insert(id) } }

        var ops = [EventOp]()
        for id in out.droppedEvents where byID[id] != nil { ops.append(EventOp(.delete, jobID: nil, eventID: id)) }
        out.droppedEvents = out.droppedEvents.filter { byID[$0] != nil }

        for index in out.jobs.indices {
            let job = out.jobs[index]
            var event = job.eventID.flatMap { byID[$0] }
            // Gone from the calendar (deleted there, or moved off): forget it; a timed job gets a new one below.
            if job.eventID != nil && event == nil { out.jobs[index].eventID = nil }
            if !job.isLive { continue }
            guard let due = job.dueWall else {
                if let event = event { ops.append(EventOp(.delete, jobID: job.id, eventID: event.id)) }
                continue
            }
            let want = Event(id: "", title: job.title, startWall: due, minutes: job.minutes ?? defaultEventMinutes)
            if event == nil {
                // Already made, but its id was never noted (the app stopped half way): take it instead of a second one.
                event = events.first { !claimed.contains($0.id) && $0.title == want.title && $0.startWall == want.startWall }
                if let found = event {
                    out.jobs[index].eventID = found.id
                    claimed.insert(found.id)
                }
            }
            if let event = event {
                if event.title != want.title || event.startWall != want.startWall || event.minutes != want.minutes {
                    ops.append(EventOp(.update, jobID: job.id, eventID: event.id, want: want))
                }
            } else {
                ops.append(EventOp(.create, jobID: job.id, eventID: nil, want: want))
            }
        }
        return (out, ops)
    }

    /// An event operation was carried out; `id` is the new event's identifier for a create.
    public static func confirm(_ op: EventOp, id: String?, in day: inout JobDay) {
        let index = op.jobID.flatMap { jobID in day.jobs.firstIndex { $0.id == jobID } }
        switch op.op {
        case .create:
            if let index = index, let id = id { day.jobs[index].eventID = id }
        case .update:
            break
        case .delete:
            if let index = index, day.jobs[index].eventID == op.eventID { day.jobs[index].eventID = nil }
            day.droppedEvents.removeAll { $0 == op.eventID }
        }
    }

    // MARK: - Notes

    public struct NotesLine: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable { case heading, job, empty }
        public var kind: Kind
        public var text: String
    }

    public struct NotesPage: Codable, Equatable, Sendable {
        public var title: String
        public var lines: [NotesLine]
    }

    private static let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    private static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September",
                                 "October", "November", "December"]

    /// "Jobs · Tuesday 15 December", from the job day's key. English on purpose, like the diary's title.
    public static func notesTitle(_ key: String) -> String {
        guard let start = dayStartWall(key) else { return "Jobs · \(key)" }
        let p = utc.dateComponents([.weekday, .day, .month], from: Date(timeIntervalSince1970: Double(start) / 1000))
        return "Jobs · \(weekdays[(p.weekday ?? 1) - 1]) \(p.day ?? 1) \(months[(p.month ?? 1) - 1])"
    }

    /// The day's note, rewritten whole on every change. Ticked jobs show ☑, the rest ☐, with folder headings
    /// when folders are set up.
    public static func notesPage(_ day: JobDay, groups: [String]) -> NotesPage {
        var lines = [NotesLine]()
        if day.jobs.isEmpty { lines.append(NotesLine(kind: .empty, text: "No jobs yet.")) }
        for section in Jobs.sections(day, groups: groups, now: 0) {
            if !groups.isEmpty { lines.append(NotesLine(kind: .heading, text: section.group ?? "other")) }
            for job in section.ids.compactMap({ day.job($0) }) {
                var parts = [String]()
                if job.status == .skipped {
                    parts.append("skipped")
                } else if job.status == .started {
                    parts.append("on it")
                }
                if let due = job.dueWall { parts.append("by \(Jobs.clockText(due))") }
                if let minutes = job.minutes { parts.append("\(minutes) min") }
                let mark = job.status == .done ? "☑" : "☐"
                lines.append(NotesLine(kind: .job, text: "\(mark) \(job.title)" + (parts.isEmpty ? "" : " · " + parts.joined(separator: " · "))))
            }
        }
        return NotesPage(title: notesTitle(day.day), lines: lines)
    }
}
