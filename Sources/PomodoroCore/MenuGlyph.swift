/// The tomato-lock beside the menu bar timer: shackle open while you work, shut for the break.
public enum MenuGlyph: Equatable, Sendable {
  case locked
  case open

  /// Locked only during the break.
  public init(phase: Phase) {
    self = phase == .onBreak ? .locked : .open
  }
}
