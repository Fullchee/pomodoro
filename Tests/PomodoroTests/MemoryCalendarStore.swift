import Foundation
import PomodoroCore

@testable import Pomodoro

/// Keeps the Mac's events in memory; a test changes access and the default calendar to have it refuse.
internal final class MemoryCalendarStore: CalendarStore {
  internal var access = BusyTimes.Source.ok
  internal var hasDefaultCalendar = true
  internal var saved: [CalendarEvent] = []
  private var onChange: () -> Void = {
    // Nobody watches until `watch`.
  }

  internal func watch(_ onChange: @escaping @MainActor () -> Void) { self.onChange = onChange }

  /// Another app changes the events, and EventKit says so.
  internal func change(to events: [CalendarEvent]) {
    saved = events
    onChange()
  }

  internal func events(in span: DateInterval) -> [CalendarEvent] {
    saved.filter { $0.start < span.end && $0.end > span.start }
  }

  internal func save(_ draft: EventDraft) {
    saved.append(.fake(draft.title, start: draft.start, end: draft.end))
  }

  internal func remove(id: String, in span: DateInterval) -> Bool {
    guard let event = events(in: span).first(where: { $0.id == id }) else {
      return false
    }
    saved.removeAll { $0 == event }
    return true
  }

  deinit {
    // Holds only test values.
  }
}

extension CalendarEvent {
  /// A timed busy event in the work account, with its title as its identifier.
  internal static func fake(_ title: String, start: Date, end: Date) -> Self {
    Self(
      title: title,
      start: start,
      end: end,
      isAllDay: false,
      showsAsFree: false,
      isDeclined: false,
      isCanceled: false,
      account: "me@citylitics.com",
      id: title
    )
  }
}
