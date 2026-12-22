/// One line of the menu bar's menu: a button when it has an action, else plain text.
public struct MenuItem: Equatable, Sendable {
  /// What a click does.
  public enum Action: Equatable, Sendable {
    /// Ends the Work session and starts its Break.
    case done
    /// Spends an Extension.
    case extend
    /// Asks for an Intention, with `seed` already in the field.
    case setIntention(seed: String)
    /// Asks for a label and starts a Work session.
    case start
  }

  /// The text shown.
  public let title: String
  /// What a click does, or nil for a line that can't be clicked.
  public let action: Action?

  /// Leave `action` out for a plain line.
  public init(_ title: String, _ action: Action? = nil) {
    self.title = title
    self.action = action
  }
}
