import Foundation

/// A Work session as the Worker takes it, in an upload and in a Day timeline edit.
internal struct WireSection: Encodable {
  /// The Worker's planned-length range: a section added by hand can run shorter than any plan allows.
  private static let minutes = 10...1_440

  internal var clientId: String
  /// Left out of the JSON when nil.
  internal var focusPlanId: String?
  internal var task: String
  internal var label: String
  internal var plannedMinutes: Int
  internal var startedAt: Date
  internal var endedAt: Date
  internal var outcome: String

  internal init(_ section: DaySection, planID: UUID?) {
    clientId = section.clientID
    focusPlanId = planID?.wireID
    task = JournalCall.clip(section.task, JournalCall.maxLabel)
    label = JournalCall.clip(section.label, JournalCall.maxLabel)
    plannedMinutes = min(max(section.plannedMinutes, Self.minutes.lowerBound), Self.minutes.upperBound)
    startedAt = section.startedAt
    endedAt = section.endedAt
    outcome = Self.outcome(section.outcome)
  }

  /// The Worker accepts only done and missed; a rested section ended before the lock, so it counts as done
  /// and a `rested` event records how.
  private static func outcome(_ outcome: SectionOutcome) -> String {
    switch outcome {
    case .done, .rested:
      "done"

    case .missed:
      "missed"
    }
  }
}
