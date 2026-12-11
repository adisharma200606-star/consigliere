import AppKit
import EventKit

/// Reads and writes the Mac's Calendar through EventKit. Calendar.app is the one place every calendar account
/// meets: if Google Calendar is added under System Settings, Internet Accounts, its events show up here and
/// anything saved here goes back up to Google by itself. So Consigliere never talks to Google directly and
/// holds no Google key.
///
/// The alert that makes the Mac (and the phone) buzz is an alarm on the event. Calendar.app shows it, not
/// Consigliere, so he stays silent: nothing here speaks or sounds by itself.
enum CalendarBridge {

    private static let store = EKEventStore()

    private static func withAccess(_ then: @escaping (Bool) -> Void) {
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents { granted, _ in then(granted) }
        } else {
            store.requestAccess(to: .event) { granted, _ in then(granted) }
        }
    }

    /// One event, as the glance shows it.
    struct Coming {
        let title: String
        let start: Date
        let allDay: Bool
    }

    /// Events from now to a week ahead, from every calendar, soonest first. `completion` runs on the main
    /// thread; nil means Consigliere may not read the Calendar.
    static func coming(limit: Int, completion: @escaping ([Coming]?) -> Void) {
        withAccess { granted in
            guard granted else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            let now = Date()
            let end = Calendar.current.date(byAdding: .day, value: 7, to: now) ?? now.addingTimeInterval(7 * 86_400)
            // Events that started earlier today but have not finished are still "on", so the search begins at
            // the start of today and the ones already over are dropped below.
            let begin = Calendar.current.startOfDay(for: now)
            let predicate = store.predicateForEvents(withStart: begin, end: end, calendars: nil)
            let items = store.events(matching: predicate)
                .filter { $0.endDate > now && $0.status != .canceled }
                .sorted { $0.startDate < $1.startDate }
                .prefix(limit)
                .map { Coming(title: $0.title ?? "", start: $0.startDate, allDay: $0.isAllDay) }
            DispatchQueue.main.async { completion(Array(items)) }
        }
    }

    /// Puts an event in the calendar Calendar.app uses for new events (Calendar, Settings, General, Default
    /// Calendar: pick the Google one there to have it sync up). `completion` runs on the main thread with
    /// true once it is saved.
    static func makeEvent(title: String, start: Date, minutes: Int, completion: @escaping (Bool) -> Void) {
        withAccess { granted in
            let target = store.defaultCalendarForNewEvents.flatMap { $0.allowsContentModifications ? $0 : nil }
                ?? store.calendars(for: .event).first { $0.allowsContentModifications }
            guard granted, let calendar = target else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            let event = EKEvent(eventStore: store)
            event.title = title
            event.calendar = calendar
            event.startDate = start
            event.endDate = start.addingTimeInterval(Double(max(minutes, 5)) * 60)
            // Ten minutes' warning, as Google's own default; if it starts sooner than that, alert at the start.
            let warning: TimeInterval = start.timeIntervalSinceNow > 15 * 60 ? -10 * 60 : 0
            event.addAlarm(EKAlarm(relativeOffset: warning))
            do {
                try store.save(event, span: .thisEvent, commit: true)
                DispatchQueue.main.async { completion(true) }
            } catch {
                NSLog("Consigliere: could not save the event: \(error)")
                DispatchQueue.main.async { completion(false) }
            }
        }
    }

    static func openCalendar() {
        _ = Opener.openApp("com.apple.iCal")
    }
}
