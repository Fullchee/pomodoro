import Foundation

internal struct WireClaim: Encodable {
  private enum CodingKeys: String, CodingKey {
    case clientId, device, label, plannedMinutes, breakMinutes, startedAt, endedAt
  }

  internal var clientId: String
  internal var device: String
  internal var label: String
  internal var plannedMinutes: Int
  internal var breakMinutes: Int
  internal var startedAt: Date
  internal var endedAt: Date?

  internal init(_ claim: NowClaim, device: String) {
    clientId = claim.clientID.wireID
    self.device = device
    label = JournalCall.clip(claim.label, JournalCall.maxLabel)
    plannedMinutes = claim.plannedMinutes
    breakMinutes = min(
      max(claim.breakMinutes, JournalCall.breakMinutes.lowerBound),
      JournalCall.breakMinutes.upperBound
    )
    startedAt = claim.startedAt
    endedAt = claim.endedAt
  }

  /// `endedAt` goes out as null rather than missing, matching the contract.
  internal func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(clientId, forKey: .clientId)
    try container.encode(device, forKey: .device)
    try container.encode(label, forKey: .label)
    try container.encode(plannedMinutes, forKey: .plannedMinutes)
    try container.encode(breakMinutes, forKey: .breakMinutes)
    try container.encode(startedAt, forKey: .startedAt)
    try container.encode(endedAt, forKey: .endedAt)
  }
}
