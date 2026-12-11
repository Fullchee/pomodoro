public import Foundation

/// A Section that ended, kept until uploaded and for 30 days of `pomo context` history.
public struct FinishedSection: Codable, Equatable, Sendable {
  /// The ID the Journal uses to dedupe uploads.
  public var clientID: UUID
  /// The ID of the plan the section belonged to.
  public var planID: UUID
  /// The plan's task.
  public var task: String
  /// The section's label.
  public var label: String
  /// The minutes the section was planned to run.
  public var plannedMinutes: Int
  /// When the section started.
  public var startedAt: Date
  /// When the section ended.
  public var endedAt: Date
  /// How the section ended.
  public var outcome: SectionOutcome

  /// The minutes the section ran, rounded.
  public var actualMinutes: Int {
    Int((endedAt.timeIntervalSince(startedAt) / Double(TimeUnits.secondsPerMinute)).rounded())
  }

  /// This section with the text and times a Day timeline edit gave it.
  internal func edited(_ section: DaySection) -> Self {
    var copy = self
    copy.task = section.task
    copy.label = section.label
    copy.startedAt = section.startedAt
    copy.endedAt = section.endedAt
    return copy
  }
}
