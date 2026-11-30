/// A change in the timeline.
public enum TimelineEvent: Equatable, Sendable {
  /// A plan took over an auto-started section in its first minutes.
  case autoStartReplaced(label: String, at: MonotonicInstant)
  case breakEnded(at: MonotonicInstant)
  case breakStarted(length: Duration, at: MonotonicInstant)
  case callHoldEnded(capReached: Bool, at: MonotonicInstant)
  case callHoldStarted(label: String, at: MonotonicInstant)
  case sectionEnded(label: String, outcome: SectionOutcome, at: MonotonicInstant)
  case sectionStarted(label: String, minutes: Int, at: MonotonicInstant)
}
