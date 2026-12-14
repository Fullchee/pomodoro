public import Foundation

/// A finished Work session on the Break lock's Day timeline, from this Mac or, through the Journal, another device.
public struct DaySection: Codable, Equatable, Sendable {
  /// The ID that matches the Journal's copy of a section to this Mac's.
  public var clientID: String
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

  internal init(_ section: FinishedSection) {
    clientID = section.clientID.wireID
    task = section.task
    label = section.label
    plannedMinutes = section.plannedMinutes
    startedAt = section.startedAt
    endedAt = section.endedAt
    outcome = section.outcome
  }

  internal init(
    clientID: String,
    task: String,
    label: String,
    plannedMinutes: Int,
    startedAt: Date,
    endedAt: Date,
    outcome: SectionOutcome
  ) {
    self.clientID = clientID
    self.task = task
    self.label = label
    self.plannedMinutes = plannedMinutes
    self.startedAt = startedAt
    self.endedAt = endedAt
    self.outcome = outcome
  }

  /// A section added by hand on the Day timeline: done, and planned for as long as it ran.
  public static func added(task: String, label: String, startedAt: Date, endedAt: Date) -> Self {
    var section = Self(
      clientID: UUID().wireID,
      task: task,
      label: label,
      plannedMinutes: 0,
      startedAt: startedAt,
      endedAt: endedAt,
      outcome: .done
    )
    section.plannedMinutes = section.actualMinutes
    return section
  }

  /// The sections that started on `day`, by start time.
  ///
  /// This Mac's copy wins over the Journal's: it holds sections not yet uploaded and works offline.
  internal static func merge(journal: [Self], local: [FinishedSection], day: String) -> [Self] {
    var byID: [String: Self] = [:]
    for section in journal + local.map(Self.init) {
      byID[section.clientID] = section
    }
    return byID.values
      .filter { JournalDay.of($0.startedAt) == day }
      .sorted { ($0.startedAt, $0.clientID) < ($1.startedAt, $1.clientID) }
  }
}
