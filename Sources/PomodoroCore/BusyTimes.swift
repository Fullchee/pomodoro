public import Foundation

/// Calendar busy times for one Toronto Day, from the Journal's `GET /api/plan/busy/mac` or the Mac's own Calendar.
public struct BusyTimes: Codable, Equatable, Sendable {
  /// Where the busy times came from.
  public enum Source: String, Codable, Equatable, Sendable {
    case ok
    case notConnected = "not-connected"
    case unreachable
    /// Calendar access for the app is off in System Settings > Privacy & Security.
    case notAllowed = "not-allowed"
    /// No Journal sync configured, so the daemon never asks for busy times.
    case notSetUp = "not-set-up"
    /// Not fetched yet.
    case unknown
  }

  /// No calendar read yet.
  public static let unread = Self(day: "", source: .unknown)

  /// The Toronto Day the busy times cover, as `yyyy-MM-dd`.
  public var day: String
  /// Where the busy times came from.
  public var source: Source
  /// The busy stretches on that day.
  public var busy: [BusyInterval]

  /// Creates busy times for a day.
  public init(day: String, source: Source, busy: [BusyInterval] = []) {
    self.day = day
    self.source = source
    self.busy = busy
  }

  /// The busy events from the Mac's own Calendar on a day.
  public init(day: String, events: [CalendarEvent]) {
    self.init(day: day, source: .ok, busy: events.filter(\.isBusy).map { BusyInterval(start: $0.start, end: $0.end) })
  }

  /// Both reads' busy stretches on `day`: `ok` when either read that day's calendar.
  public func merged(with other: Self, on day: String) -> Self {
    let reads = [self, other].filter { $0.day == day }
    let isRead = reads.contains { $0.source == .ok }
    let reason = reads.first { $0.source != .unknown }?.source ?? .unknown
    return Self(day: day, source: isRead ? .ok : reason, busy: reads.flatMap(\.busy))
  }

  /// The start of today's next event after `now`; nil with none, or with no busy times for today.
  public func nextStart(after now: Date) -> Date? {
    guard day == JournalDay.of(now) else {
      return nil
    }
    return busy.map(\.start).filter { $0 > now }.min()
  }

  /// The minutes an auto-started section may run now, or nil when it may not start.
  ///
  /// With no busy times for today, the offline default holds: no event, the full base length.
  public func autoStartMinutes(at now: Date, base: Int, gapMinutes: Int) -> Int? {
    guard day == JournalDay.of(now) else {
      return base
    }
    if busy.contains(where: { $0.start <= now && now < $0.end }) {
      return nil
    }
    guard let next = nextStart(after: now) else {
      return base
    }
    let free = Int(next.timeIntervalSince(now) / Double(TimeUnits.secondsPerMinute)) - gapMinutes
    guard free >= Rules.sectionMinutes.lowerBound else {
      return nil
    }
    return min(base, free)
  }
}
