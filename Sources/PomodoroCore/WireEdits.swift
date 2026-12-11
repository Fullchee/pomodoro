import Foundation

/// The body of `POST api/pomodoro/sections/mac`.
internal struct WireEdits: Encodable {
  internal struct Saved: Encodable {
    internal var clientId: String
    internal var focusPlanId: String?
    internal var task: String
    internal var label: String
    internal var plannedMinutes: Int
    internal var startedAt: Date
    internal var endedAt: Date
    internal var outcome: String
  }

  /// The Worker's planned-length range: a section added by hand can run shorter than any plan allows.
  private static let minutes = 10...1_440

  internal var device: String
  internal var saved: [Saved]
  internal var deleted: [String]

  internal init(_ edits: [SectionEdit], device: String) {
    self.device = device
    saved = edits.compactMap { edit in
      guard case .saved(let section, let planID) = edit else {
        return nil
      }
      return Saved(
        clientId: section.clientID,
        focusPlanId: planID?.wireID,
        task: JournalCall.clip(section.task, JournalCall.maxLabel),
        label: JournalCall.clip(section.label, JournalCall.maxLabel),
        plannedMinutes: min(max(section.plannedMinutes, Self.minutes.lowerBound), Self.minutes.upperBound),
        startedAt: section.startedAt,
        endedAt: section.endedAt,
        outcome: JournalCall.wireOutcome(section.outcome)
      )
    }
    deleted = edits.compactMap { edit in
      guard case .deleted(let clientID) = edit else {
        return nil
      }
      return clientID
    }
  }
}
