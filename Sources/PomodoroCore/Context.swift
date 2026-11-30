public import Foundation

/// What `pomo context` gives an agent to plan with: today's busy times, the mood cap and how past sections went.
public struct PlanContext: Codable, Equatable, Sendable {
  public struct PastSection: Codable, Equatable, Sendable {
    public var task: String
    public var label: String
    public var startedAt: Date
    public var plannedMinutes: Int
    public var actualMinutes: Int
    public var outcome: SectionOutcome
  }

  public var now: Date
  /// The Toronto Day the busy times and Check-in zone belong to.
  public var day: String
  /// `ok` when `busy` is today's calendar; otherwise plan as if there were no events.
  public var calendar: BusyTimes.Source
  public var busy: [BusyInterval]
  /// The zone of today's newest Check-in from the lock screen, if any.
  public var checkInZone: CheckInZone?
  public var minSectionMinutes: Int
  /// 45, or the Storm or Rain cap when today's newest Check-in is Storm or Rain.
  public var maxSectionMinutes: Int
  /// Sections end at least this long before an event.
  public var calendarGapMinutes: Int
  public var rules: Rules
  public var status: Status
  /// The last 30 days, oldest first.
  public var history: [PastSection]

  init(
    now: Date, busy: BusyTimes, zone: CheckInZone?, rules: Rules, status: Status, history: [FinishedSection]
  ) {
    self.now = now
    day = JournalDay.of(now)
    let today = busy.day == day
    calendar = today ? busy.source : .unknown
    self.busy = today ? busy.busy : []
    checkInZone = zone
    minSectionMinutes = Rules.sectionMinutes.lowerBound
    maxSectionMinutes = rules.maxSectionMinutes(zone: zone)
    calendarGapMinutes = rules.calendarGapMinutes
    self.rules = rules
    self.status = status
    // History is pruned only when a section ends, so a Mac unused for a month still holds older sections.
    self.history = history.filter { now.timeIntervalSince($0.startedAt) <= JournalSync.historyLength }.map {
      PastSection(
        task: $0.task, label: $0.label, startedAt: $0.startedAt, plannedMinutes: $0.plannedMinutes,
        actualMinutes: $0.actualMinutes, outcome: $0.outcome)
    }
  }
}

extension Rules {
  /// Storm or Rain lowers the fixed cap to the Storm or Rain setting; it never raises it.
  public func maxSectionMinutes(zone: CheckInZone?) -> Int {
    guard let zone, zone.capsSections else { return Rules.sectionMinutes.upperBound }
    return min(stormOrRainCapMinutes, Rules.sectionMinutes.upperBound)
  }
}
