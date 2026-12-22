internal import Foundation

/// The app's last Activity, and what the daemon may still believe of it.
///
/// The call, the Held meeting and the idle time need a fresh report; the calendar stays after the app quits.
internal struct LastActivity {
  private struct Report {
    var activity: Activity
    var at: MonotonicInstant
  }

  /// The app polls 4 times a second, so an older report means the app is gone.
  private static let lifetime = Duration.seconds(lifetimeSeconds)
  private static let lifetimeSeconds = 5

  private var last: Report?

  /// Today's busy times from the Mac's own Calendar.
  internal var busy: BusyTimes { last?.activity.busy ?? .unread }

  internal mutating func take(_ activity: Activity, at now: MonotonicInstant) {
    last = Report(activity: activity, at: now)
  }

  /// What the Mac is doing at one moment, given as the same instant on both clocks.
  internal func reading(
    at now: MonotonicInstant, wall: Date, slept: Duration, meetingPatterns: [String]
  ) -> MacReading {
    let report = fresh(at: now)
    let inHeldMeeting = report?.activity.busy.hasHeldMeeting(at: wall, patterns: meetingPatterns) ?? false
    return MacReading(
      now: now,
      slept: slept,
      inCall: report?.activity.call.isCall ?? false,
      heldMeetingDay: inHeldMeeting ? JournalDay.of(wall) : nil,
      idleSince: report.map { $0.at - .seconds($0.activity.idleSeconds) },
      nextEventAt: busy.nextStart(after: wall).map { now + .seconds($0.timeIntervalSince(wall)) }
    )
  }

  /// What the mic and camera are doing; nil once the report is too old to trust.
  internal func call(at now: MonotonicInstant) -> CallReading? {
    fresh(at: now)?.activity.call
  }

  /// The minutes an auto-started Work session may run now; nil with no recent input, or no room before an event.
  ///
  /// It is the default length, under the Storm or Rain cap for `zone`, and its Break ends before the next event.
  /// Unknown busy times mean no event.
  internal func autoStartMinutes(at now: MonotonicInstant, wall: Date, rules: Rules, zone: CheckInZone?) -> Int? {
    guard let report = fresh(at: now), report.activity.isActive else {
      return nil
    }
    let longest = min(Rules.defaultSectionMinutes, rules.maxSectionMinutes(zone: zone))
    guard let free = busy.freeMinutes(from: wall) else {
      return longest
    }
    let room = free - rules.minutesBeforeEvent
    return room >= Rules.sectionMinutes.lowerBound ? min(longest, room) : nil
  }

  private func fresh(at now: MonotonicInstant) -> Report? {
    last.flatMap { now - $0.at <= Self.lifetime ? $0 : nil }
  }
}
