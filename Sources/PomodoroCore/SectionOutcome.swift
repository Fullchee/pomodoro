/// How a section ended.
public enum SectionOutcome: String, Codable, Equatable, Sendable {
  /// Finished early or on time with `done`.
  case done
  /// The lock came down first.
  case missed
  /// Sleep or idle at least as long as the break ended it; that time counts as the break.
  case rested
}
