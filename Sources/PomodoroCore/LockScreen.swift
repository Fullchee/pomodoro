/// One lock to show: the Break lock, or the Start lock before an auto-start.
public struct LockScreen: Equatable, Sendable {
  /// The big text in the middle of every shield.
  public let lines: [String]
  /// Time left in the Break; nil on the Start lock, which has no next Work session to stripe on the Day timeline.
  public let breakLeft: Duration?
  /// The Storm to Sun picker shows.
  public let checkInDue: Bool
  /// The label to ask "Did you do it?" about, or nil once answered.
  public let review: String?
  /// The Intention field shows.
  public let intentionDue: Bool
  /// Seeds the Intention field each time it appears.
  public let prefill: String?
  /// The button that adds time to the Break shows; the Start lock has no Break to grow.
  public let extendsBreak: Bool
  /// The "Add 30 min" title, or nil to hide that button.
  public let extendTitle: String?

  /// Lists every part of the lock, so a test can spell out the whole screen.
  public init(
    lines: [String],
    breakLeft: Duration?,
    checkInDue: Bool,
    review: String?,
    intentionDue: Bool,
    prefill: String?,
    extendsBreak: Bool,
    extendTitle: String?
  ) {
    self.lines = lines
    self.breakLeft = breakLeft
    self.checkInDue = checkInDue
    self.review = review
    self.intentionDue = intentionDue
    self.prefill = prefill
    self.extendsBreak = extendsBreak
    self.extendTitle = extendTitle
  }
}
