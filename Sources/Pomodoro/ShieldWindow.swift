import AppKit
import PomodoroCore

/// Borderless window that can take key focus, so keystrokes never fall through to another app.
internal final class ShieldWindow: NSWindow {
  override internal var canBecomeKey: Bool { true }
  override internal var canBecomeMain: Bool { true }

  deinit {
    // Holds no state beyond the window AppKit owns.
  }
}
