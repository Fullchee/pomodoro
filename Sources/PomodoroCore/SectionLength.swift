/// How long a section's run lasts, and the Break it earns when it ends on time.
public struct SectionLength: Equatable, Sendable {
  /// The run's minutes, with any extensions.
  public let minutes: Int
  /// The predicted Break; the one the run gets depends on when it really ends.
  public let breakMinutes: Int

  /// Creates a length from a run's minutes and its predicted Break.
  public init(minutes: Int, breakMinutes: Int) {
    self.minutes = minutes
    self.breakMinutes = breakMinutes
  }
}
