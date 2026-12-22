import Foundation
import PomodoroCore

/// The Mac's calendar events: EventKit, or memory in tests.
@MainActor
internal protocol CalendarStore: AnyObject {
  /// `ok` when events can be read and changed; `unknown` until the user answers the access prompt.
  var access: BusyTimes.Source { get }
  /// Whether Calendar.app has a calendar for new events.
  var hasDefaultCalendar: Bool { get }

  /// Asks for access once, then calls `onChange` on the answer and whenever an event changes.
  func watch(_ onChange: @escaping @MainActor () -> Void)
  /// The events that overlap a span of time.
  func events(in span: DateInterval) -> [CalendarEvent]
  /// Saves an event to the default calendar.
  func save(_ draft: EventDraft) throws
  /// Deletes the first event in the span with this identifier; false when there is none.
  func remove(id: String, in span: DateInterval) throws -> Bool
}
