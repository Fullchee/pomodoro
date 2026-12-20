/// A change in the timeline.
public enum TimelineEvent: Equatable, Sendable {
  /// A plan took over an auto-started section in its first minutes.
  case autoStartReplaced(label: String, at: MonotonicInstant)
  case breakEnded(at: MonotonicInstant)
  case breakExtended(minutes: Int, at: MonotonicInstant)
  case breakStarted(length: Duration, at: MonotonicInstant)
  case callHoldEnded(reason: HoldReason, capReached: Bool, at: MonotonicInstant)
  case callHoldStarted(label: String, reason: HoldReason, at: MonotonicInstant)
  /// Set on the break lock for the next section, or while idle for the next auto-start.
  case intentionSet(String, at: MonotonicInstant)
  /// The running section's intention changed.
  case relabeled(from: String, to: String, at: MonotonicInstant)
  case reviewed(label: String, review: SectionReview, at: MonotonicInstant)
  case sectionEnded(label: String, outcome: SectionOutcome, at: MonotonicInstant)
  /// The running section got more time; `minutes` is its new length.
  case sectionExtended(label: String, minutes: Int, at: MonotonicInstant)
  /// `extended`: an Extension ended a Break to start this run, so it earns the long Break.
  case sectionStarted(label: String, minutes: Int, extended: Bool = false, at: MonotonicInstant)
}
