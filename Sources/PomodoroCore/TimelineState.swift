/// What the timeline is doing now.
public enum TimelineState: Codable, Equatable, Sendable {
  /// The section ran out during a call or a Held meeting; the break waits for both to end or the cap.
  case callHold(ActiveSection, reason: HoldReason)
  case idle
  case onBreak(ActiveBreak)
  case working(ActiveSection)

  /// Decodes a state, including a CallHold saved before holds had a reason, so an upgrade keeps a running hold.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    guard container.allKeys.count == 1, let key = container.allKeys.first else {
      throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "not one state"))
    }
    switch key {
    case .callHold:
      let hold = try container.nestedContainer(keyedBy: CallHoldCodingKeys.self, forKey: key)
      self = .callHold(
        try hold.decode(ActiveSection.self, forKey: ._0),
        reason: try hold.decodeIfPresent(HoldReason.self, forKey: .reason) ?? .call
      )

    case .idle:
      self = .idle

    case .onBreak:
      let rest = try container.nestedContainer(keyedBy: OnBreakCodingKeys.self, forKey: key)
      self = .onBreak(try rest.decode(ActiveBreak.self, forKey: ._0))

    case .working:
      let active = try container.nestedContainer(keyedBy: WorkingCodingKeys.self, forKey: key)
      self = .working(try active.decode(ActiveSection.self, forKey: ._0))
    }
  }
}
