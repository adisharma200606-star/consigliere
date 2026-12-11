import AppKit
import EventKit

/// Writes to the Mac's Calendar through EventKit. Calendar.app is the one place every calendar account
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

    /// Mirrors a timed reminder as a half-hour event in the calendar Calendar.app uses for new events
    /// (Calendar, Settings, General, Default Calendar: pick the Google one there to have it sync up).
    /// Failures are only logged.
    static func mirror(title: String, start: Date) {
        let minutes = 30
        withAccess { granted in
            let target = store.defaultCalendarForNewEvents.flatMap { $0.allowsContentModifications ? $0 : nil }
                ?? store.calendars(for: .event).first { $0.allowsContentModifications }
            guard granted, let calendar = target else {
                NSLog("Consigliere: no calendar to mirror the reminder into (access \(granted))")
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
            } catch {
                NSLog("Consigliere: could not save the event: \(error)")
            }
        }
    }
}
