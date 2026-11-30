/// A section of a plan that is running now.
public struct ActiveSection: Codable, Equatable, Sendable {
  /// The plan the section belongs to.
  public var plan: Plan
  /// The section's position in the plan.
  public var index: Int
  /// When the section started.
  public var startedAt: MonotonicInstant
  /// When the section ends.
  public var endsAt: MonotonicInstant
  /// Started by the daemon because I was active with nothing running.
  public var autoStarted: Bool

  /// The planned section that is running.
  public var section: PlannedSection { plan.sections[index] }

  internal init(plan: Plan, index: Int, startedAt: MonotonicInstant, endsAt: MonotonicInstant, autoStarted: Bool) {
    self.plan = plan
    self.index = index
    self.startedAt = startedAt
    self.endsAt = endsAt
    self.autoStarted = autoStarted
  }

  /// Decodes a section, including one saved before auto-start existed.
  ///
  /// A timeline saved before auto-start still loads, so an upgrade keeps the running section.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    plan = try container.decode(Plan.self, forKey: .plan)
    index = try container.decode(Int.self, forKey: .index)
    startedAt = try container.decode(MonotonicInstant.self, forKey: .startedAt)
    endsAt = try container.decode(MonotonicInstant.self, forKey: .endsAt)
    autoStarted = try container.decodeIfPresent(Bool.self, forKey: .autoStarted) ?? false
  }
}
