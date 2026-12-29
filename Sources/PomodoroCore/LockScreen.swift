/// One lock to show: the Break lock, or the Start lock before an auto-start.
public struct LockScreen: Equatable, Sendable {
  /// The plan's Work session after the Break.
  public struct NextSection: Equatable, Sendable {
    /// The section's label.
    public let label: String
    /// The plan's task.
    public let task: String
    /// Its planned length.
    public let minutes: Int

    /// Lists every part, so a test can spell out the whole section.
    public init(label: String, task: String, minutes: Int) {
      self.label = label
      self.task = task
      self.minutes = minutes
    }

    /// Nil after a plan's last section.
    internal init?(after status: Status) {
      guard let next = status.nextLabel, let length = status.nextMinutes, let section = status.section else {
        return nil
      }
      self.init(label: next, task: section.task, minutes: length)
    }
  }

  /// The big text in the middle of every shield.
  public let lines: [String]
  /// The part of the Break this is; nil on the Start lock.
  public let phase: BreakPhase?
  /// Time left in the Break; nil on the Start lock.
  public let breakLeft: Duration?
  /// Striped on the Day timeline; nil on the Start lock and after a plan's last section.
  public let nextSection: NextSection?
  /// The Storm to Sun picker shows.
  public let checkInDue: Bool
  /// The label to ask "Did you do it?" about, or nil once answered.
  public let review: String?
  /// The Intention field shows.
  public let intentionDue: Bool
  /// Seeds the Intention field the first time it appears on a lock.
  public let prefill: String?
  /// The button that adds time to the Break shows.
  public let extendsBreak: Bool
  /// The "Add 30 min" title, or nil to hide that button.
  public let extendTitle: String?

  /// The agenda, Day timeline and Stand-up note show: in the review phase and on the Start lock.
  public var showsDay: Bool { phase == nil || phase == .review }

  /// Lists every part of the lock, so a test can spell out the whole screen.
  public init(
    lines: [String],
    phase: BreakPhase?,
    breakLeft: Duration?,
    nextSection: NextSection?,
    checkInDue: Bool,
    review: String?,
    intentionDue: Bool,
    prefill: String?,
    extendsBreak: Bool,
    extendTitle: String?
  ) {
    self.lines = lines
    self.phase = phase
    self.breakLeft = breakLeft
    self.nextSection = nextSection
    self.checkInDue = checkInDue
    self.review = review
    self.intentionDue = intentionDue
    self.prefill = prefill
    self.extendsBreak = extendsBreak
    self.extendTitle = extendTitle
  }
}
