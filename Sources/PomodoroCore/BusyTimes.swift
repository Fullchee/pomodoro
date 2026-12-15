public import Foundation

/// Calendar busy times for one Toronto Day, from the Mac's own Calendar.
///
/// Every busy-time rule lives here: which events count as busy, that only today's count, and Meeting pattern matching.
public struct BusyTimes: Codable, Equatable, Sendable {
  /// Where the busy times came from.
  public enum Source: String, Codable, Equatable, Sendable {
    case ok
    /// Calendar access for the app is off in System Settings > Privacy & Security.
    case notAllowed = "not-allowed"
    /// Not fetched yet.
    case unknown
  }

  /// A busy event with its title, so a Meeting pattern can match it.
  internal struct Event: Codable, Equatable, Sendable {
    internal var title: String
    internal var start: Date
    internal var end: Date

    internal init(title: String, start: Date, end: Date) {
      self.title = title
      self.start = start
      self.end = end
    }

    /// An app built before busy times carried titles sends untitled stretches.
    internal init(from decoder: any Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
      start = try container.decode(Date.self, forKey: .start)
      end = try container.decode(Date.self, forKey: .end)
    }
  }

  private enum CodingKeys: String, CodingKey {
    case day
    case readSource = "source"
    // Titled events keep the untitled stretches' key, so a daemon built before titles still reads them.
    case events = "busy"
  }

  /// No calendar read yet.
  public static let unread = Self(day: "", source: .unknown)

  /// The Toronto Day the busy times cover, as `yyyy-MM-dd`.
  public var day: String
  private var readSource: Source
  internal var events: [Event]

  /// Busy times that could not be read, with the reason in `source`.
  public init(day: String, source: Source) {
    self.day = day
    readSource = source
    events = []
  }

  /// The busy events from the Mac's own Calendar on a day.
  public init(day: String, events: [CalendarEvent]) {
    self.day = day
    readSource = .ok
    self.events = events.filter(\.isBusy).map { Event(title: $0.title, start: $0.start, end: $0.end) }
  }

  /// Where today's busy times came from; `unknown` when the read is another day's.
  public func source(at now: Date) -> Source {
    day == JournalDay.of(now) ? readSource : .unknown
  }

  /// Today's busy stretches without titles; empty when the busy times are another day's.
  public func intervals(at now: Date) -> [BusyInterval] {
    todaysEvents(at: now).map { BusyInterval(start: $0.start, end: $0.end) }
  }

  /// The start of today's next event after `now`; nil with none, or with no busy times for today.
  public func nextStart(after now: Date) -> Date? {
    todaysEvents(at: now).map(\.start).filter { $0 > now }.min()
  }

  /// The minutes an auto-started section may run now, or nil when it may not start.
  ///
  /// With no busy times for today, the offline default holds: no event, the full base length.
  public func autoStartMinutes(at now: Date, base: Int, gapMinutes: Int) -> Int? {
    if todaysEvents(at: now).contains(where: { $0.start <= now && now < $0.end }) {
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

  /// Whether one of today's events is on at `now` with a title that contains a Meeting pattern, ignoring case.
  public func hasHeldMeeting(at now: Date, patterns: [String]) -> Bool {
    todaysEvents(at: now).contains { event in
      event.start <= now && now < event.end
        && patterns.contains { event.title.range(of: $0, options: .caseInsensitive) != nil }
    }
  }

  private func todaysEvents(at now: Date) -> [Event] {
    day == JournalDay.of(now) ? events : []
  }
}
