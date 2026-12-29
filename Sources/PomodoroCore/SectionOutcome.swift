/// How a section ended.
public enum SectionOutcome: String, Codable, Equatable, Sendable {
  /// Finished early or on time with `done`.
  case done
  /// The lock came down first.
  case missed
  /// Sleep or idle at least as long as the break ended it; that time counts as the break.
  case rested

  /// How the CLI and the activity log say it; the raw value is for storage and JSON only.
  public var title: String {
    switch self {
    case .done:
      "done"

    case .missed:
      "ran out of time"

    case .rested:
      "rested"
    }
  }
}
