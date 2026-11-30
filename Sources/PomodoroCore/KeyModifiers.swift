/// The modifier keys held during a key event, decoded from `CGEventFlags` by the app.
public struct KeyModifiers: OptionSet, Equatable, Sendable {
  /// Command.
  public static let command = Self(rawValue: 1 << 0)
  /// Control.
  public static let control = Self(rawValue: 1 << 1)
  /// Option.
  public static let option = Self(rawValue: 1 << 2)
  /// Shift.
  public static let shift = Self(rawValue: 1 << 3)
  /// The fn or globe key.
  ///
  /// macOS also sets it on arrow keys.
  public static let function = Self(rawValue: 1 << 4)

  /// The bit set.
  public let rawValue: Int

  /// Creates the set from its bits.
  public init(rawValue: Int) {
    self.rawValue = rawValue
  }
}
