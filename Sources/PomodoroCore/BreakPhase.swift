/// The part of a Break the lock is in: the review, then the rest, then the Intention.
public enum BreakPhase: Equatable, Sendable {
  /// The end: the Intention, the extend buttons and any Check-in or review still unanswered.
  case intention
  /// The middle: the time left, one suggestion and the body check.
  case rest
  /// The start: the Check-in, "Did you do it?", Stand-up note and Day timeline.
  case review

  /// `length` is the whole Break; `restStarted` is whether "Rest" was pressed in it.
  internal init(remaining: Duration, length: Duration, restStarted: Bool) {
    if remaining <= .minutes(Rules.breakIntentionMinutes) {
      self = .intention
    } else if restStarted || length - remaining >= .minutes(Rules.breakReviewMinutes) {
      self = .rest
    } else {
      self = .review
    }
  }
}
