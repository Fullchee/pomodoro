import CoreGraphics

@testable import PomodoroCore

/// A lock in memory; a test changes the grant, the screens and the coverage to have it fail.
@MainActor
internal final class MemoryLock: CheckedLock {
  internal var screens: [CGRect]
  /// The shields a new lock puts up for the screens.
  internal var cover: ([CGRect]) -> [CGRect] = \.self
  /// Whether macOS lets the app tap keys.
  internal var isGranted = true
  internal private(set) var isLocked = false
  internal private(set) var shields: [CGRect] = []
  internal private(set) var tapEnabled = false

  internal init(screens: [CGRect]) {
    self.screens = screens
  }

  internal func raiseTestShields() {
    shields = cover(screens)
    tapEnabled = isGranted
  }

  internal func removeTestShields() {
    shields = []
    tapEnabled = false
  }

  internal func start(_ selfTest: SelfTest) {
    isLocked = true
    shields = cover(screens)
    tapEnabled = isGranted
    selfTest.lockStarted()
  }

  internal func lift(_ selfTest: SelfTest) {
    selfTest.lockWillLift()
    isLocked = false
    shields = []
    tapEnabled = false
  }

  deinit {
    // Holds only test values.
  }
}
