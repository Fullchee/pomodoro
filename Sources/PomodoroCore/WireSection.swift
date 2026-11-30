import Foundation

internal struct WireSection: Encodable {
  internal var clientId: String
  internal var focusPlanId: String
  internal var task: String
  internal var label: String
  internal var plannedMinutes: Int
  internal var startedAt: Date
  internal var endedAt: Date
  internal var outcome: String

  internal init(_ section: FinishedSection) {
    clientId = section.clientID.wireID
    focusPlanId = section.planID.wireID
    task = JournalCall.clip(section.task, JournalCall.maxLabel)
    label = JournalCall.clip(section.label, JournalCall.maxLabel)
    plannedMinutes = section.plannedMinutes
    startedAt = section.startedAt
    endedAt = section.endedAt
    outcome = JournalCall.wireOutcome(section.outcome)
  }
}
