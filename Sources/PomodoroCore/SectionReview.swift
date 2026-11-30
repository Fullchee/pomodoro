/// The break lock's "Did you do it?" answer about the section the break follows.
public enum SectionReview: String, Codable, Equatable, Sendable {
  case no
  case partly
  case yes

  /// The lock's buttons, from best to worst.
  public static let buttonOrder: [Self] = [.yes, .partly, .no]

  /// The button title on the lock.
  public var title: String {
    switch self {
    case .yes:
      "Yes"

    case .no:
      "No"

    case .partly:
      "Partly"
    }
  }
}
