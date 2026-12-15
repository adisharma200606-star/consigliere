import Foundation
import XCTest
@testable import ConsigliereCore

/// JobSync must reproduce fixtures/sync.json, written by reference-js/sync.test.js: every case's new day and
/// operations, and the day after each operation is confirmed. The named tests below pick out one rule each, so
/// a failure says which rule broke.
final class JobSyncTests: XCTestCase {

    private struct Ctx: Decodable {
        let now: Int?
        let today: String?
        let fetched: Bool
        let groups: [String]
        let bindings: [String: String]
    }

    private struct Confirm: Decodable {
        let index: Int
        let id: String?
    }

    /// A reminders case or a calendar case. The items and the operations are read as one kind or the other.
    private struct Case: Decodable {
        let name: String
        let kind: String
        let day: JobDay
        let ctx: Ctx
        let reminders: [JobSync.Reminder]
        let events: [JobSync.Event]
        let resultDay: JobDay
        let reminderOps: [JobSync.ReminderOp]
        let eventOps: [JobSync.EventOp]
        let confirms: [Confirm]
        let confirmed: JobDay

        private enum Keys: String, CodingKey { case name, kind, day, ctx, items, result, confirms, confirmed }
        private enum ResultKeys: String, CodingKey { case day, ops }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            name = try c.decode(String.self, forKey: .name)
            kind = try c.decode(String.self, forKey: .kind)
            day = try c.decode(JobDay.self, forKey: .day)
            ctx = try c.decode(Ctx.self, forKey: .ctx)
            let result = try c.nestedContainer(keyedBy: ResultKeys.self, forKey: .result)
            resultDay = try result.decode(JobDay.self, forKey: .day)
            if kind == "reminders" {
                reminders = try c.decode([JobSync.Reminder].self, forKey: .items)
                reminderOps = try result.decode([JobSync.ReminderOp].self, forKey: .ops)
                events = []
                eventOps = []
            } else {
                events = try c.decode([JobSync.Event].self, forKey: .items)
                eventOps = try result.decode([JobSync.EventOp].self, forKey: .ops)
                reminders = []
                reminderOps = []
            }
            confirms = try c.decode([Confirm].self, forKey: .confirms)
            confirmed = try c.decode(JobDay.self, forKey: .confirmed)
        }
    }

    private struct NotesFixture: Decodable {
        let day: JobDay
        let groups: [String]
        let page: JobSync.NotesPage
    }

    private struct TitleFixture: Decodable {
        let key: String
        let title: String
    }

    private struct FileFixture: Decodable {
        let catalog: [CatalogEntry]
        let cases: [Case]
        let notes: [NotesFixture]
        let titles: [TitleFixture]
    }

    private func load() throws -> FileFixture {
        return try Fixtures.load(FileFixture.self, "sync.json")
    }

    /// Runs one case by name and checks it against the reference. Returns what Swift made, for extra checks.
    @discardableResult
    private func check(_ name: String, file: StaticString = #filePath, line: UInt = #line) throws -> (day: JobDay, reminderOps: [JobSync.ReminderOp], eventOps: [JobSync.EventOp]) {
        let fixture = try load()
        let c = try XCTUnwrap(fixture.cases.first { $0.name == name }, "no case called \(name)", file: file, line: line)
        return run(c, catalog: fixture.catalog, file: file, line: line)
    }

    private func run(_ c: Case, catalog: [CatalogEntry], file: StaticString = #filePath, line: UInt = #line) -> (day: JobDay, reminderOps: [JobSync.ReminderOp], eventOps: [JobSync.EventOp]) {
        if c.kind == "reminders" {
            let context = JobSync.Context(now: c.ctx.now ?? 0, today: c.ctx.today ?? "", fetched: c.ctx.fetched, catalog: catalog,
                                          bindings: c.ctx.bindings, groups: c.ctx.groups)
            let result = JobSync.reminders(c.day, c.reminders, context: context)
            XCTAssertEqual(result.day, c.resultDay, c.name, file: file, line: line)
            XCTAssertEqual(result.ops, c.reminderOps, c.name, file: file, line: line)
            var confirmed = result.day
            for confirm in c.confirms { JobSync.confirm(result.ops[confirm.index], id: confirm.id, in: &confirmed) }
            XCTAssertEqual(confirmed, c.confirmed, "\(c.name), confirmed", file: file, line: line)
            return (result.day, result.ops, [])
        }
        let result = JobSync.calendar(c.day, c.events, fetched: c.ctx.fetched)
        XCTAssertEqual(result.day, c.resultDay, c.name, file: file, line: line)
        XCTAssertEqual(result.ops, c.eventOps, c.name, file: file, line: line)
        var confirmed = result.day
        for confirm in c.confirms { JobSync.confirm(result.ops[confirm.index], id: confirm.id, in: &confirmed) }
        XCTAssertEqual(confirmed, c.confirmed, "\(c.name), confirmed", file: file, line: line)
        return (result.day, [], result.ops)
    }

    func testEveryCaseAgreesWithTheReference() throws {
        let fixture = try load()
        XCTAssertGreaterThanOrEqual(fixture.cases.count, 20)
        for c in fixture.cases { run(c, catalog: fixture.catalog) }
    }

    // MARK: - Pulling from Reminders

    func testAFailedFetchDeletesNothing() throws {
        let result = try check("a failed fetch changes nothing")
        XCTAssertEqual(result.day.jobs.count, 2)
        XCTAssertTrue(result.reminderOps.isEmpty)
    }

    func testDeletedInRemindersRemovesItsLiveJob() throws {
        let result = try check("deleted in Reminders removes its live job")
        XCTAssertEqual(result.day.jobs.map(\.title), ["call dad"])
        XCTAssertEqual(result.day.droppedEvents, ["e1"])
    }

    func testAListEmptiedAllAtOnceDeletesNothing() throws {
        let result = try check("a list emptied all at once deletes nothing")
        XCTAssertEqual(result.day.jobs.count, 2)
        XCTAssertEqual(result.reminderOps.map(\.op), [.create, .create])
    }

    func testCompletedInRemindersTicksTheJob() throws {
        XCTAssertEqual(try check("completed in Reminders ticks the job").day.jobs.first?.status, .done)
    }

    func testUntickedInRemindersReopensTheJob() throws {
        XCTAssertEqual(try check("unticked in Reminders after it was done reopens the job").day.jobs.first?.status, .open)
        try check("a done job whose reminder is gone stays, unlinked")
    }

    func testATitleEditedInRemindersRenamesTheJob() throws {
        XCTAssertEqual(try check("a title edited in Reminders renames the job").day.jobs.first?.title, "read a chapter")
        try check("a time set in Reminders today moves the job")
    }

    func testNewRemindersBecomeJobsAndOtherDaysAreLeftAlone() throws {
        let result = try check("new reminders become jobs, read like typed ones")
        XCTAssertEqual(result.day.jobs.map(\.title), ["read", "call dad", "milk, eggs", "watch the match"])
        XCTAssertEqual(result.day.jobs.first?.minutes, 30)
        try check("moved to another day in Reminders leaves today")
    }

    // MARK: - Pushing to Reminders

    func testJobsGoToReminders() throws {
        let result = try check("jobs go to Reminders: made, ticked, skipped, retimed")
        XCTAssertEqual(result.reminderOps.map(\.op), [.create, .update, .update, .update])
        XCTAssertEqual(result.reminderOps.map(\.notes), ["30 min", nil, "skipped", nil])
    }

    func testAJobDeletedHereDeletesItsReminder() throws {
        let result = try check("a job deleted here deletes its reminder, and it never comes back as a job")
        XCTAssertEqual(result.reminderOps.map(\.op), [.delete])
        try check("a deletion already done in Reminders is forgotten")

        var day = JobDay(day: "2026-10-11")
        day.add([JobDraft(title: "gym")], now: 0)
        day.jobs[0].reminderID = "r5"
        day.jobs[0].eventID = "e5"
        XCTAssertTrue(day.remove("j1"))
        XCTAssertEqual(day.droppedReminders, ["r5"])
        XCTAssertEqual(day.droppedEvents, ["e5"])
    }

    func testNoDuplicateCreates() throws {
        // Made, then the app stopped before noting its id: the next round takes it.
        XCTAssertTrue(try check("a reminder already made is taken, not made twice").reminderOps.isEmpty)
        try check("a new identifier for the same reminder keeps the job")
        try check("a reminder dated today keeps its date")

        // A create, confirmed, then EventKit announcing our own change: the next round finds nothing to do.
        var day = JobDay(day: "2026-10-11")
        day.add([JobDraft(title: "read", minutes: 30)], now: 0)
        let context = JobSync.Context(now: 0, today: "2026-10-11", fetched: true)
        let first = JobSync.reminders(day, [], context: context)
        XCTAssertEqual(first.ops.map(\.op), [.create])
        day = first.day
        JobSync.confirm(first.ops[0], id: "r1", in: &day)
        let list = [JobSync.Reminder(id: "r1", title: "read")]
        let second = JobSync.reminders(day, list, context: context)
        XCTAssertEqual(second.ops, [])
        XCTAssertEqual(second.day, day, "no second job either")
    }

    func testRolloverKeepsTheLink() throws {
        let result = try check("rollover keeps the link")
        XCTAssertEqual(result.day.jobs.map(\.reminderID), [nil, "r1"])

        var yesterday = JobDay(day: "2026-10-10")
        yesterday.add([JobDraft(title: "call dad", dueWall: 1_000)], now: 0)
        yesterday.jobs[0].reminderID = "r1"
        yesterday.jobs[0].reminderSeen = ReminderState(title: "call dad", dueDay: "2026-10-10", dueMin: 0, done: false)
        yesterday.jobs[0].eventID = "e1"
        yesterday.droppedReminders = ["r9"]
        let today = Jobs.rollover(yesterday, to: "2026-10-11")
        XCTAssertEqual(today.jobs[0].reminderID, "r1")
        XCTAssertEqual(today.jobs[0].reminderSeen, yesterday.jobs[0].reminderSeen)
        XCTAssertNil(today.jobs[0].eventID, "yesterday's event stays as history")
        XCTAssertEqual(today.droppedReminders, ["r9"], "a deletion not yet passed on still is")
    }

    // MARK: - Calendar and Notes

    func testTimedJobsGoToTheCalendar() throws {
        let result = try check("timed jobs go to the calendar")
        XCTAssertEqual(result.eventOps.map(\.op), [.delete, .create, .delete, .update])
        XCTAssertEqual(result.eventOps[1].minutes, 45)
        try check("a failed calendar fetch changes nothing")
        try check("an event already made is taken, not made twice")
    }

    func testTheDaysNote() throws {
        let fixture = try load()
        for t in fixture.titles { XCTAssertEqual(JobSync.notesTitle(t.key), t.title) }
        XCTAssertEqual(JobSync.notesTitle("2026-12-15"), "Jobs · Tuesday 15 December")
        XCTAssertGreaterThanOrEqual(fixture.notes.count, 3)
        for n in fixture.notes { XCTAssertEqual(JobSync.notesPage(n.day, groups: n.groups), n.page) }
    }

    func testDates() {
        XCTAssertEqual(JobSync.dayStartWall("2026-10-11"), 1_791_676_800_000)
        XCTAssertEqual(JobSync.dateOfWall(1_791_676_800_000 + 86_400_000 + 30 * 60_000), "2026-10-12")
        XCTAssertNil(JobSync.dayStartWall("soon"))
    }

    func testOldJobFilesStillLoad() throws {
        let old = #"{"day":"2026-10-11","jobs":[{"id":"j1","title":"read"}]}"#
        let day = try JSONDecoder().decode(JobDay.self, from: Data(old.utf8))
        XCTAssertNil(day.jobs[0].reminderID)
        XCTAssertNil(day.jobsNoteID)
        XCTAssertEqual(day.droppedReminders, [])
    }
}
