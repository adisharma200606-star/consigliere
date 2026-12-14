import Foundation

/// When the app should next look at the jobs.
///
/// Until December 2026 the app looked every 30 seconds, all day, whether or not anything could have changed:
/// about 2,900 wake-ups a day for what is, on most days, three moments (the list opening at 10:00, the new job
/// day at 04:00, and the first time he is back at the Mac after 10:00). This works out the next moment that can
/// matter, so the app can sleep until then.
///
/// It does not decide anything about jobs. `shouldOpenList` and `nextNudge` still decide; this only says when
/// asking them again could give a different answer. Being early is harmless (they just say "not yet"); being
/// late is the bug to avoid, so whenever the answer depends on something only the Mac knows at that moment
/// (how long since a key was pressed), it falls back to the old 30 seconds.
///
/// Swift only, not in reference-js: it plans nothing and opens nothing, it only times the asking. The test checks
/// it against `shouldOpenList` itself, so the two cannot drift apart.
extension Jobs {
    /// How often to look while the answer depends on whether he is at the Mac: the old check's 30 seconds.
    public static let checkPollMs = 30_000
    /// The longest the app waits between two looks, whatever happens. A safety net, not a schedule: it catches
    /// the wall clock moving in a way macOS does not announce (summer time), or anything else not foreseen here.
    public static let safetyGapMs = 5 * 60_000

    /// The wall time at which the current job day began (the 04:00 at or before `now`).
    public static func jobDayStart(_ now: Int) -> Int {
        let shiftedNow = now - rolloverHour * hour
        return shiftedNow - (((shiftedNow % day) + day) % day) + rolloverHour * hour
    }

    /// The wall time, within the job day that began at `dayStart`, of a clock time in minutes after midnight.
    /// Small hours belong to the end of the day, as everywhere else here (00:30 is the evening's 00:30).
    static func wallInJobDay(_ dayStart: Int, minutes: Int) -> Int {
        return dayStart + (shifted(minutes) - rolloverHour * 60) * minute
    }

    /// The next wall time worth looking at the jobs again: never later than `now + safetyGapMs`, never earlier
    /// than `now` plus a moment.
    ///
    /// - `listOpens`: the once-a-day list is switched on (`jobs.openListAt` is set).
    /// - `fliesOut`: he may fly out about jobs (`character.roam`, off by default). Whether he comes out depends
    ///   on how long the Mac has been idle, which only polling can learn, so then this is always 30 seconds.
    public static func nextCheck(_ jobDay: JobDay, now: Int, settings: JobSettings = JobSettings(),
                                 listOpens: Bool, fliesOut: Bool) -> Int {
        let dayStart = jobDayStart(now)
        // The new job day at 04:00, and the safety net.
        var next = min(dayStart + day, now + safetyGapMs)

        if fliesOut {
            next = min(next, now + checkPollMs)
        }

        if listOpens && !jobDay.listOpened {
            let opensAt = wallInJobDay(dayStart, minutes: settings.openAtMin)
            let bedAt = wallInJobDay(dayStart, minutes: settings.bedtimeMin)
            if let quietUntil = jobDay.quietUntil, now < quietUntil {
                // "quiet" holds the list back until it ends; nothing can happen before then.
                next = min(next, max(quietUntil, opensAt))
            } else if now < opensAt {
                next = min(next, opensAt)
            } else if now < bedAt {
                // Time to open, but it only opens once he has touched the Mac in the last two minutes (or a Focus
                // ends, or the notch closes). None of that is announced, so look every 30 seconds until it opens.
                next = min(next, now + checkPollMs)
            }
            // After bedtime it waits for the next job day, which `next` already covers.
        }
        return max(next, now + 1)
    }
}
