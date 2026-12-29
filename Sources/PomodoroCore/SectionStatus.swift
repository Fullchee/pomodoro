/// The section running, or the one a break follows, as `pomo status` shows it.
public struct SectionStatus: Codable, Equatable, Sendable {
  /// The plan's task.
  public var task: String
  /// The section's label.
  public var label: String
  /// 1-based position in the plan.
  public var number: Int
  /// The number of sections in the plan.
  public var count: Int
  /// The section's length in minutes, with any extensions.
  public var minutes: Int
  /// Only during a break: how the section ended.
  public var outcome: SectionOutcome?
  /// The break after this section.
  public var breakMinutes: Int
  /// Only during a break: the minutes worked before it, which set its length.
  public var workMinutes: Int?
  /// Only during a break: the Storm or Rain Check-in that lengthened it.
  public var breakLengthenedBy: CheckInZone?
  /// Whether the daemon started the section.
  public var autoStarted: Bool

  internal init(
    _ plan: Plan, index: Int, minutes: Int, outcome: SectionOutcome?, breakLength: Duration, autoStarted: Bool
  ) {
    task = plan.task
    label = plan.sections[index].label
    number = index + 1
    count = plan.sections.count
    self.minutes = minutes
    self.outcome = outcome
    breakMinutes = Display.wholeMinutes(breakLength)
    self.autoStarted = autoStarted
  }
}
