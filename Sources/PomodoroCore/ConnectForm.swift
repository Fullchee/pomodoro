/// What a service asks for when you connect it from the menu, as data the app draws.
public struct ConnectForm: Equatable, Sendable {
  /// One text box.
  public struct Field: Equatable, Sendable {
    /// Shown while the box is empty.
    public let placeholder: String
    /// The text the box starts with.
    public let value: String
    /// Whether the box hides what you type.
    ///
    /// The first secret field starts with the cursor.
    public let isSecret: Bool

    internal static func plain(_ value: String, placeholder: String) -> Self {
      Self(placeholder: placeholder, value: value, isSecret: false)
    }

    /// Starts blank, so a saved token never shows again.
    internal static func secret(placeholder: String) -> Self {
      Self(placeholder: placeholder, value: "", isSecret: true)
    }
  }

  /// The menu item that opens the form; it says whether the service is connected.
  public let menuTitle: String
  /// The form's heading.
  public let title: String
  /// The text under the heading.
  public let help: String
  /// The web page to copy the token from, opened with the form.
  public let tokenPage: String
  /// The text boxes, top to bottom.
  public let fields: [Field]
}
