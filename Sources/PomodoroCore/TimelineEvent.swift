/// A change in the timeline.
public enum TimelineEvent: Equatable, Sendable {
  /// A plan took over an auto-started section in its first minutes.
  case autoStartReplaced(label: String, at: MonotonicInstant)
  case breakEnded(at: MonotonicInstant)
  case breakExtended(minutes: Int, at: MonotonicInstant)
  case breakStarted(length: Duration, at: MonotonicInstant)
  case callHoldEnded(reason: HoldReason, capReached: Bool, at: MonotonicInstant)
  /// `call`: the call that was on, or nil when only a Held meeting holds the Break.
  case callHoldStarted(label: String, reason: HoldReason, call: CallReading?, at: MonotonicInstant)
  /// An Extension ran; the first of its events. `label` names the section it gave more time.
  case extended(label: String, at: MonotonicInstant)
  /// Set on the break lock for the next section, or while idle for the next auto-start.
  case intentionSet(String, at: MonotonicInstant)
  /// A plan began; every section until the next one belongs to it.
  case planStarted(task: String, at: MonotonicInstant)
  /// The running section's intention changed.
  case relabeled(from: String, to: String, at: MonotonicInstant)
  case reviewed(label: String, review: SectionReview, at: MonotonicInstant)
  /// `breakMinutes`: the Break the section earned, or nil when rest already counted as its Break.
  case sectionEnded(label: String, outcome: SectionOutcome, breakMinutes: Int?, at: MonotonicInstant)
  /// The running section got more time; `length` is its new one.
  case sectionExtended(label: String, length: SectionLength, at: MonotonicInstant)
  /// `autoStarted`: a plan can still take the section over in its first minutes.
  case sectionStarted(label: String, length: SectionLength, autoStarted: Bool = false, at: MonotonicInstant)
}
