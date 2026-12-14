import Foundation
import XCTest
@testable import ConsigliereCore

/// `Jobs.nextCheck`: when the app looks at the jobs again. Swift only (it times the asking, it decides nothing),
/// so it is checked here against `shouldOpenList` itself rather than against a fixture.
final class JobsScheduleTests: XCTestCase {
    /// A wall time on Saturday 11 October 2026 (or another day of that month), as the JS tests write it.
    private func at(_ h: Int, _ m: Int = 0, day: Int = 11) -> Int {
        var parts = DateComponents()
        parts.year = 2026
        parts.month = 10
        parts.day = day
        parts.hour = h
        parts.minute = m
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return Int(calendar.date(from: parts)!.timeIntervalSince1970 * 1000)
    }

    private let fresh = JobDay(day: "2026-10-11")

    func testTheJobDayStartsAtFour() {
        XCTAssertEqual(Jobs.jobDayStart(at(10)), at(4))
        XCTAssertEqual(Jobs.jobDayStart(at(4)), at(4))
        XCTAssertEqual(Jobs.jobDayStart(at(3, 59, day: 12)), at(4), "the small hours belong to the evening before")
        XCTAssertEqual(Jobs.jobDayStart(at(4, 0, day: 12)), at(4, 0, day: 12))
    }

    func testBeforeTheListOpensItWaitsForTheTime() {
        XCTAssertEqual(Jobs.nextCheck(fresh, now: at(9, 58), listOpens: true, fliesOut: false), at(10))
        // Further away than the safety gap: the safety gap.
        XCTAssertEqual(Jobs.nextCheck(fresh, now: at(8), listOpens: true, fliesOut: false), at(8, 5))
    }

    func testWhileTheListIsDueItLooksEvery30Seconds() {
        XCTAssertEqual(Jobs.nextCheck(fresh, now: at(10), listOpens: true, fliesOut: false), at(10) + 30_000)
        XCTAssertEqual(Jobs.nextCheck(fresh, now: at(23, 59), listOpens: true, fliesOut: false), at(23, 59) + 30_000)
    }

    func testOnceTheListHasOpenedOnlyTheNewDayAndTheSafetyNetAreLeft() {
        var day = fresh
        day.markListOpened()
        XCTAssertEqual(Jobs.nextCheck(day, now: at(12), listOpens: true, fliesOut: false), at(12, 5))
        XCTAssertEqual(Jobs.nextCheck(day, now: at(3, 58, day: 12), listOpens: true, fliesOut: false), at(4, 0, day: 12),
                       "the new job day at 04:00")
        // The same when the once-a-day list is switched off.
        XCTAssertEqual(Jobs.nextCheck(fresh, now: at(12), listOpens: false, fliesOut: false), at(12, 5))
    }

    func testAfterBedtimeTheListWaitsForTheNextDay() {
        XCTAssertEqual(Jobs.nextCheck(fresh, now: at(1, 0, day: 12), listOpens: true, fliesOut: false), at(1, 5, day: 12))
    }

    func testQuietHoldsTheListBack() {
        var day = fresh
        day.quietUntil = at(4, 0, day: 12)
        XCTAssertEqual(Jobs.nextCheck(day, now: at(11), listOpens: true, fliesOut: false), at(11, 5), "no 30-second looks while quiet")
        day.quietUntil = at(11, 2)
        XCTAssertEqual(Jobs.nextCheck(day, now: at(11), listOpens: true, fliesOut: false), at(11, 2), "looks again when quiet ends")
    }

    func testFlyingOutKeepsThe30SecondLook() {
        var day = fresh
        day.markListOpened()
        XCTAssertEqual(Jobs.nextCheck(day, now: at(15), listOpens: true, fliesOut: true), at(15) + 30_000)
    }

    func testNeverNowAndNeverLaterThanTheSafetyGap() {
        for minute in stride(from: 0, to: 24 * 60, by: 7) {
            let now = at(4) + minute * 60_000
            for opened in [false, true] {
                var day = fresh
                if opened { day.markListOpened() }
                let next = Jobs.nextCheck(day, now: now, listOpens: true, fliesOut: false)
                XCTAssertGreaterThan(next, now)
                XCTAssertLessThanOrEqual(next, now + Jobs.safetyGapMs)
            }
        }
    }

    /// The point of it all: between now and the next look, the list can never have become due unseen.
    /// Walked through a whole job day in 10-second steps, for someone always at the Mac (idle 0), with the
    /// default settings and with an evening opening time.
    func testTheListNeverBecomesDueBetweenTwoLooks() {
        let settingsList = [JobSettings(), JobSettings(openAtMin: 19 * 60 + 15), JobSettings(bedtimeMin: 23 * 60, openAtMin: 23 * 60 + 30)]
        for settings in settingsList {
            var now = at(4)
            let end = at(4, 0, day: 12)
            while now < end {
                let next = Jobs.nextCheck(fresh, now: now, settings: settings, listOpens: true, fliesOut: false)
                if !Jobs.shouldOpenList(fresh, now: now, settings: settings, quiet: false, idleSeconds: 0) {
                    var t = now + 10_000
                    while t < next {
                        XCTAssertFalse(Jobs.shouldOpenList(fresh, now: t, settings: settings, quiet: false, idleSeconds: 0),
                                       "due at \(Jobs.clockText(t)) but the next look is \(Jobs.clockText(next))")
                        t += 10_000
                    }
                }
                now = next
            }
        }
    }
}
