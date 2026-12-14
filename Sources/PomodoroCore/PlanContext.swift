public import Foundation

/// What `pomo context` gives an agent to plan with: today's busy times, the mood cap and how past sections went.
public struct PlanContext: Codable, Equatable, Sendable {
  /// A section from the history, as an agent sees it.
  public struct PastSection: Codable, Equatable, Sendable {
    /// The plan's task.
    public var task: String
    /// The section's label.
    public var label: String
    /// When the section started.
    public var startedAt: Date
    /// The minutes the section was planned to run.
    public var plannedMinutes: Int
    /// The minutes the section ran.
    public var actualMinutes: Int
    /// How the section ended.
    public var outcome: SectionOutcome
  }

  /// The wall-clock time the context was read.
  public var now: Date
  /// The Toronto Day the busy times and Check-in zone belong to.
  public var day: String
  /// `ok` when `busy` is today's calendar; otherwise plan as if there were no events.
  public var calendar: BusyTimes.Source
  /// Today's busy stretches; empty when the calendar isn't today's.
  public var busy: [BusyInterval]
  /// The zone of today's newest Check-in from the lock screen, if any.
  public var checkInZone: CheckInZone?
  /// The shortest section allowed, in minutes.
  public var minSectionMinutes: Int
  /// 45, or the Storm or Rain cap when today's newest Check-in is Storm or Rain.
  public var maxSectionMinutes: Int
  /// Sections end at least this long before an event.
  public var calendarGapMinutes: Int
  /// The current settings.
  public var rules: Rules
  /// A busy event whose title contains one of these is a Held meeting; `status.meetingHoldToday` says if one can hold.
  public var meetingPatterns: [String]
  /// The daemon's status when the context was read.
  public var status: Status
  /// The last 30 days, oldest first.
  public var history: [PastSection]

  internal init(
    now: Date,
    busy: BusyTimes,
    zone: CheckInZone?,
    rules: Rules,
    meetingPatterns: [String],
    status: Status,
    history: [FinishedSection]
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
    self.meetingPatterns = meetingPatterns
    self.status = status
    // History is pruned only when a section ends, so a Mac unused for a month still holds older sections.
    self.history = history.filter { now.timeIntervalSince($0.startedAt) <= JournalSync.historyLength }.map { section in
      PastSection(
        task: section.task,
        label: section.label,
        startedAt: section.startedAt,
        plannedMinutes: section.plannedMinutes,
        actualMinutes: section.actualMinutes,
        outcome: section.outcome
      )
    }
  }
}
