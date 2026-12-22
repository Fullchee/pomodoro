import Foundation
import Testing

/// Lets a suite show windows without ending the test process early.
///
/// AppKit stops the main run loop after a window is ordered. `NSApp.run` starts it again, but the test runner's main
/// function exits with 0, so the tests still to run would count as passed.
internal struct ShowsWindowsTrait: SuiteTrait {
  /// A stop ends only the innermost run, so this one takes it and runs again; the test runner exits when it's done.
  private static let keepMainRunLoopRunning: Void = CFRunLoopPerformBlock(
    CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue
  ) {
    while true { CFRunLoopRun() }
  }

  internal func prepare(for _: Test) {
    Self.keepMainRunLoopRunning
  }
}

extension Trait where Self == ShowsWindowsTrait {
  internal static var showsWindows: Self { Self() }
}
