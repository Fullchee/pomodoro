/// The break lock's "Did you do it?" answer about the section the break follows.
public enum SectionReview: String, Codable, CaseIterable, Equatable, Sendable {
  case done = "yes"
  case notDone = "no"
  case partly

  /// The lock's buttons, from best to worst.
  public static let buttonOrder: [Self] = [.done, .partly, .notDone]

  /// The button title on the lock.
  public var title: String {
    switch self {
    case .done:
      "Yes"

    case .notDone:
      "No"

    case .partly:
      "Partly"
    }
  }
}
