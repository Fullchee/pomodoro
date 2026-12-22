import EventKit
import Foundation
import PomodoroCore

/// Every calendar account added in System Settings > Internet Accounts, through EventKit.
internal final class EventKitCalendarStore: CalendarStore {
  private let store = EKEventStore()
  private var observer: (any NSObjectProtocol)?

  internal var access: BusyTimes.Source {
    switch EKEventStore.authorizationStatus(for: .event) {
    case .fullAccess:
      .ok

    case .notDetermined:
      .unknown

    default:
      .notAllowed
    }
  }

  internal var hasDefaultCalendar: Bool { store.defaultCalendarForNewEvents != nil }

  internal func watch(_ onChange: @escaping @MainActor () -> Void) {
    observer = NotificationCenter.default.addObserver(
      forName: .EKEventStoreChanged, object: store, queue: .main
    ) { _ in
      MainActor.assumeIsolated { onChange() }
    }
    Task {
      _ = try? await store.requestFullAccessToEvents()
      onChange()
    }
  }

  internal func events(in span: DateInterval) -> [CalendarEvent] {
    storedEvents(in: span).map { event in
      CalendarEvent(
        title: event.title ?? "",
        start: event.startDate,
        end: event.endDate,
        isAllDay: event.isAllDay,
        showsAsFree: event.availability == .free,
        isDeclined: event.attendees?.first(where: \.isCurrentUser)?.participantStatus == .declined,
        isCanceled: event.status == .canceled,
        account: event.calendar.source.title,
        id: event.eventIdentifier ?? ""
      )
    }
  }

  internal func save(_ draft: EventDraft) throws {
    let event = EKEvent(eventStore: store)
    event.calendar = store.defaultCalendarForNewEvents
    event.title = draft.title
    event.startDate = draft.start
    event.endDate = draft.end
    try store.save(event, span: .thisEvent)
  }

  /// `event(withIdentifier:)` returns a recurring event's first occurrence, so the lookup scans the span.
  internal func remove(id: String, in span: DateInterval) throws -> Bool {
    guard let event = storedEvents(in: span).first(where: { $0.eventIdentifier == id }) else {
      return false
    }
    try store.remove(event, span: .thisEvent)
    return true
  }

  private func storedEvents(in span: DateInterval) -> [EKEvent] {
    store.events(matching: store.predicateForEvents(withStart: span.start, end: span.end, calendars: nil))
  }

  isolated deinit {
    if let observer { NotificationCenter.default.removeObserver(observer) }
  }
}
