public import CoreGraphics

/// What the self-test sees and moves of the lock: AppKit windows and the key tap, or memory in tests.
@preconcurrency
@MainActor
public protocol CheckedLock: AnyObject {
  /// Whether a real lock shows.
  var isLocked: Bool { get }
  /// The frame of every screen.
  var screens: [CGRect] { get }
  /// The frame of every lock window that shows, real or invisible.
  var shields: [CGRect] { get }
  /// Whether the key tap is on.
  var tapEnabled: Bool { get }

  /// Covers every screen with a new invisible shield and turns the key tap on; never called during a real lock.
  func raiseTestShields()
  /// Undoes `raiseTestShields`.
  func removeTestShields()
}
