import EventKit
import Foundation
import PomodoroCore

/// Today's events from the Mac's own Calendar: every account added in System Settings > Internet Accounts.
///
/// Needs Calendar full access; the first launch asks. The root daemon can't read it, so the app does.
@MainActor
internal final class LocalCalendar {
  internal enum SaveError: LocalizedError {
    case noAccess
    case noDefaultCalendar
    case eventGone

    internal var errorDescription: String? {
      switch self {
      case .noAccess:
        "Calendar access is off: turn it on in System Settings > Privacy & Security > Calendars"

      case .noDefaultCalendar:
        "No default calendar: pick one in Calendar > Settings > General"

      case .eventGone:
        "The event is already gone"
      }
    }
  }

  /// How often the Mac's busy times are re-read.
  private static let refreshSeconds: TimeInterval = 300

  private let store = EKEventStore()
  private var today = BusyTimes.unread
  private var readAt: Date?
  private var observer: (any NSObjectProtocol)?

  /// Today's events as of the last read, for the break lock's list.
  internal private(set) var events: [CalendarEvent] = []

  /// Why the calendar can't be read, or nil when it can.
  private var accessProblem: BusyTimes.Source? {
    switch EKEventStore.authorizationStatus(for: .event) {
    case .fullAccess:
      nil

    case .notDetermined:
      .unknown

    default:
      .notAllowed
    }
  }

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
      if let problem = accessProblem {
        events = []
        today = BusyTimes(day: day, source: problem)
      } else {
        events = read(now: now)
        today = BusyTimes(day: day, events: events)
      }
      readAt = now
    }
    return today
  }

  /// Saves an event to the calendar Calendar.app puts new events in.
  internal func add(_ draft: EventDraft) throws {
    guard accessProblem == nil else {
      throw SaveError.noAccess
    }
    guard let calendar = store.defaultCalendarForNewEvents else {
      throw SaveError.noDefaultCalendar
    }
    let event = EKEvent(eventStore: store)
    event.calendar = calendar
    event.title = draft.title
    event.startDate = draft.start
    event.endDate = draft.end
    try store.save(event, span: .thisEvent)
    readAt = nil
  }

  /// Deletes one event; a recurring event loses only today's occurrence.
  ///
  /// `event(withIdentifier:)` returns a recurring event's first occurrence, so the lookup scans today's events.
  internal func remove(id: String, now: Date) throws {
    guard accessProblem == nil else {
      throw SaveError.noAccess
    }
    guard let event = todaysEvents(now: now).first(where: { $0.eventIdentifier == id }) else {
      throw SaveError.eventGone
    }
    try store.remove(event, span: .thisEvent)
    readAt = nil
  }

  private func todaysEvents(now: Date) -> [EKEvent] {
    let start = JournalDay.calendar.startOfDay(for: now)
    guard let end = JournalDay.calendar.date(byAdding: .day, value: 1, to: start) else {
      preconditionFailure("every Toronto day has a next day")
    }
    return store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
  }

  private func read(now: Date) -> [CalendarEvent] {
    todaysEvents(now: now).map { event in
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

  isolated deinit {
    if let observer { NotificationCenter.default.removeObserver(observer) }
  }
}
