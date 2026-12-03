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
  /// The answer to "Did you do it?"; nil until answered.
  public var review: SectionReview?

  /// The section this break follows.
  public var section: PlannedSection { plan.sections[index] }
  /// The section after this break; nil after a plan's last section.
  internal var nextSection: PlannedSection? {
    plan.sections.indices.contains(index + 1) ? plan.sections[index + 1] : nil
  }

  /// An untitled section has nothing to check against, so the lock asks only about a named one.
  internal var reviewDue: Bool {
    review == nil && section.label != Plan.untitled
  }

  /// The break never ends without the next section's intention.
  internal func canEnd(at now: MonotonicInstant) -> Bool {
    endsAt <= now && intention != nil
  }
}
