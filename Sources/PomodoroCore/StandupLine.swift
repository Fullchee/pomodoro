/// One line of the stand-up note on the break lock.
///
/// A bullet is "• " after one tab per level below the top.
///
/// The lock blocks Command, so lists are plain text: "- " starts one, Return continues it, Tab and Shift-Tab nest it.
public struct StandupLine: Equatable, Sendable {
  internal static let bullet = "• "
  private static let typedBullets: Set = ["- ", "* "]

  /// 0 for a plain line, 1 for a top-level bullet, 2 for a bullet under it.
  public var level: Int
  /// The line's text after its bullet.
  public var text: String

  /// The line as stored in the note.
  public var stored: String {
    level == 0 ? text : String(repeating: "\t", count: level - 1) + Self.bullet + text
  }

  /// The bullet a new line after this one starts with, or nil when Return should end the list.
  public var nextPrefix: String? {
    guard level > 0, !text.isEmpty else {
      return nil
    }
    return Self(level: level, text: "").stored
  }

  /// The line with its typed dash or asterisk bullet turned into a real one.
  ///
  /// Nil when the line starts with neither "- " nor "* ".
  public var convertingTypedBullet: Self? {
    guard level == 0, let typed = Self.typedBullets.first(where: text.hasPrefix) else {
      return nil
    }
    return Self(level: 1, text: String(text.dropFirst(typed.count)))
  }

  /// Reads a line's bullet level and text.
  public init(_ line: String) {
    let tabs = line.prefix { $0 == "\t" }.count
    let rest = line.dropFirst(tabs)
    guard rest.hasPrefix(Self.bullet) else {
      level = 0
      text = line
      return
    }
    level = tabs + 1
    text = String(rest.dropFirst(Self.bullet.count))
  }

  /// Creates a line at a level.
  public init(level: Int, text: String) {
    self.level = level
    self.text = text
  }

  /// The line one level deeper (Tab) or shallower (Shift-Tab); a top-level bullet outdents to plain text.
  public func indented(by step: Int) -> Self? {
    guard level > 0 else {
      return nil
    }
    return Self(level: max(level + step, 0), text: text)
  }
}
