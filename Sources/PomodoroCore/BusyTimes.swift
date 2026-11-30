public import Foundation

/// Calendar busy times for one Toronto Day, as `GET /api/plan/busy/mac` answered.
public struct BusyTimes: Codable, Equatable, Sendable {
  /// Where the busy times came from.
  public enum Source: String, Codable, Equatable, Sendable {
    case ok
    case notConnected = "not-connected"
    case unreachable
    /// Never fetched, or the Journal isn't set up.
    case unknown
  }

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
    guard let next = busy.map(\.start).filter({ $0 > now }).min() else {
      return base
    }
    let free = Int(next.timeIntervalSince(now) / Double(TimeUnits.secondsPerMinute)) - gapMinutes
    guard free >= Rules.sectionMinutes.lowerBound else {
      return nil
    }
    return min(base, free)
  }
}
