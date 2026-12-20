/// A break running after a section of a plan.
public struct ActiveBreak: Codable, Equatable, Sendable {
  /// The plan the break belongs to.
  public var plan: Plan
  /// The section this break follows.
  public var index: Int
  /// How the section before this break ended.
  public var outcome: SectionOutcome
  /// When the break started.
  public var startedAt: MonotonicInstant
  /// When the break ends.
  public var endsAt: MonotonicInstant
  /// The next section's label.
  ///
  /// The break holds past `endsAt` until it's set.
  public var intention: String?
  /// How long the run before this break lasted, with any extensions.
  public var minutes: Int
  /// Minutes worked in the run before this break, which set its length.
  public var workMinutes: Int
  /// The answer to "Did you do it?"; nil until answered.
  public var review: SectionReview?

  /// The section this break follows.
  public var section: PlannedSection { plan.sections[index] }
  /// The section after this break; nil after a plan's last section.
  internal var nextSection: PlannedSection? {
    plan.sections.indices.contains(index + 1) ? plan.sections[index + 1] : nil
  }

  /// The lock asks "Did you do it?" once per break.
  internal var reviewDue: Bool {
    review == nil
  }

  internal init(
    plan: Plan,
    index: Int,
    minutes: Int,
    workMinutes: Int,
    outcome: SectionOutcome,
    startedAt: MonotonicInstant,
    endsAt: MonotonicInstant
  ) {
    self.plan = plan
    self.index = index
    self.minutes = minutes
    self.workMinutes = workMinutes
    self.outcome = outcome
    self.startedAt = startedAt
    self.endsAt = endsAt
  }

  /// Decodes a break, including one saved before extensions or scaled breaks existed.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    plan = try container.decode(Plan.self, forKey: .plan)
    index = try container.decode(Int.self, forKey: .index)
    outcome = try container.decode(SectionOutcome.self, forKey: .outcome)
    startedAt = try container.decode(MonotonicInstant.self, forKey: .startedAt)
    endsAt = try container.decode(MonotonicInstant.self, forKey: .endsAt)
    minutes = try container.decodeIfPresent(Int.self, forKey: .minutes) ?? plan.sections[index].minutes
    workMinutes = try container.decodeIfPresent(Int.self, forKey: .workMinutes) ?? minutes
    intention = try container.decodeIfPresent(String.self, forKey: .intention)
    review = try container.decodeIfPresent(SectionReview.self, forKey: .review)
  }

  /// The break never ends without the next section's intention.
  internal func canEnd(at now: MonotonicInstant) -> Bool {
    endsAt <= now && intention != nil
  }
}
