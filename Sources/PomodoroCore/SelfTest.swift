public import CoreGraphics

/// Checks a lock: every screen covered by a lock window, and the key tap on.
///
/// Any failure is tamper trigger 7.
public enum SelfTest {
  /// The checks that fail, or an empty list when the lock holds.
  public static func check(screens: [CGRect], shields: [CGRect], tapEnabled: Bool) -> [SelfTestFailure] {
    var failures: [SelfTestFailure] = screens.isEmpty ? [.noScreens] : []
    for (index, screen) in screens.enumerated() where !shields.contains(where: { $0.contains(screen) }) {
      failures.append(.screenUncovered(index: index))
    }
    if !tapEnabled { failures.append(.tapOff) }
    return failures
  }
}
