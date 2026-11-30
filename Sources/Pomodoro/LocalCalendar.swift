import EventKit
import Foundation
import PomodoroCore

/// Today's events from the Mac's own Calendar: every account added in System Settings > Internet Accounts.
///
/// Needs Calendar full access; the first launch asks. The root daemon can't read it, so the app does.
@MainActor
internal final class LocalCalendar {
  /// Matches the daemon's Journal refresh.
  private static let refreshSeconds: TimeInterval = 300

  private let store = EKEventStore()
  private var today = BusyTimes(day: "", source: .unknown)
  private var readAt: Date?
  private var observer: (any NSObjectProtocol)?

  /// Asks for access once and re-reads whenever an event changes.
  internal func start() {
    observer = NotificationCenter.default.addObserver(
      forName: .EKEventStoreChanged, object: store, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.readAt = nil }
    }
    Task {
      _ = try? await store.requestFullAccessToEvents()
      readAt = nil
    }
  }

  /// Today's busy times, re-read when the day changes, an event changes or 5 minutes pass.
  internal func busyTimes(at now: Date) -> BusyTimes {
    let day = JournalDay.of(now)
    if today.day != day || readAt.map({ now.timeIntervalSince($0) >= Self.refreshSeconds }) ?? true {
      today = read(day: day, now: now)
      readAt = now
    }
    return today
  }

  private func read(day: String, now: Date) -> BusyTimes {
    switch EKEventStore.authorizationStatus(for: .event) {
    case .fullAccess:
      break

    case .notDetermined:
      return BusyTimes(day: day, source: .unknown)

    default:
      return BusyTimes(day: day, source: .notAllowed)
    }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = JournalDay.timeZone
    let start = calendar.startOfDay(for: now)
    guard let end = calendar.date(byAdding: .day, value: 1, to: start) else {
      preconditionFailure("every Toronto day has a next day")
    }
    let events = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
    return BusyTimes(
      day: day,
      events: events.map { event in
        CalendarEvent(
          start: event.startDate,
          end: event.endDate,
          isAllDay: event.isAllDay,
          showsAsFree: event.availability == .free,
          isDeclined: event.attendees?.first(where: \.isCurrentUser)?.participantStatus == .declined,
          isCanceled: event.status == .canceled
        )
      }
    )
  }

  isolated deinit {
    if let observer { NotificationCenter.default.removeObserver(observer) }
  }
}
