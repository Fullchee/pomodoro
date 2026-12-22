import Foundation
import PomodoroCore

/// Today's events and busy times from the Mac's own Calendar, and the changes the Break lock makes to them.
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

  /// One read of the calendar, so the events and busy times always match.
  private struct Reading {
    static let maxAge: TimeInterval = 300

    let takenAt: Date
    let events: [CalendarEvent]
    let busyTimes: BusyTimes

    func isCurrent(at now: Date) -> Bool {
      busyTimes.day == JournalDay.of(now) && now.timeIntervalSince(takenAt) < Self.maxAge
    }
  }

  private let store: any CalendarStore
  /// Nil until the first read, and again after a change.
  private var lastReading: Reading?

  internal init(store: any CalendarStore) {
    self.store = store
  }

  private static func day(of now: Date) -> DateInterval {
    guard let day = JournalDay.calendar.dateInterval(of: .day, for: now) else {
      preconditionFailure("every date falls on a Toronto day")
    }
    return day
  }

  /// Asks for access once and re-reads whenever an event changes.
  internal func start() {
    store.watch { [weak self] in self?.lastReading = nil }
  }

  /// Today's events; none when the calendar can't be read.
  ///
  /// Like the busy times, at most 5 minutes old, and never from before a new Day or a change.
  internal func events(at now: Date) -> [CalendarEvent] {
    reading(at: now).events
  }

  /// Today's busy times, or why the calendar can't be read.
  internal func busyTimes(at now: Date) -> BusyTimes {
    reading(at: now).busyTimes
  }

  /// Saves an event to the calendar Calendar.app puts new events in.
  internal func add(_ draft: EventDraft) throws {
    guard store.access == .ok else {
      throw SaveError.noAccess
    }
    guard store.hasDefaultCalendar else {
      throw SaveError.noDefaultCalendar
    }
    try store.save(draft)
    lastReading = nil
  }

  /// Deletes one of today's events; a recurring event loses only today's occurrence.
  internal func remove(id: String, now: Date) throws {
    guard store.access == .ok else {
      throw SaveError.noAccess
    }
    guard try store.remove(id: id, in: Self.day(of: now)) else {
      throw SaveError.eventGone
    }
    lastReading = nil
  }

  private func reading(at now: Date) -> Reading {
    if let lastReading, lastReading.isCurrent(at: now) {
      return lastReading
    }
    let reading = read(at: now)
    lastReading = reading
    return reading
  }

  private func read(at now: Date) -> Reading {
    let day = JournalDay.of(now)
    let access = store.access
    guard access == .ok else {
      return Reading(takenAt: now, events: [], busyTimes: BusyTimes(day: day, source: access))
    }
    let events = store.events(in: Self.day(of: now))
    return Reading(takenAt: now, events: events, busyTimes: BusyTimes(day: day, events: events))
  }

  deinit {
    // The store stops its own watch.
  }
}
