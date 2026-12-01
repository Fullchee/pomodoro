import AppKit
import PomodoroCore

/// Borderless window that can take key focus, so keystrokes never fall through to another app.
internal final class ShieldWindow: NSWindow {
  private static let red: CGFloat = 0.08
  private static let green: CGFloat = 0.1
  private static let blue: CGFloat = 0.14
  /// The shield's dark slate fill.
  internal static let color = NSColor(calibratedRed: red, green: green, blue: blue, alpha: 1)

  private let editor = LockFieldEditor()

  override internal var canBecomeKey: Bool { true }
  override internal var canBecomeMain: Bool { true }

  /// The intention field edits through an editor with no menu: Look Up, Services and web search activate other apps.
  override internal func fieldEditor(_: Bool, for _: Any?) -> NSText? {
    editor
  }

  deinit {
    // Holds no state beyond the window AppKit owns.
  }
}
