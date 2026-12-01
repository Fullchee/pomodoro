import CoreGraphics

/// A lock self-test check that failed.
public enum SelfTestFailure: Equatable, Sendable, CustomStringConvertible {
  case noScreens
  case screenUncovered(index: Int)
  case tapOff

  /// A message naming the failed check.
  public var description: String {
    switch self {
    case .noScreens:
      "No screens found"

    case .screenUncovered(let index):
      "Screen \(index + 1) is not covered by a lock window"

    case .tapOff:
      "Keyboard event tap is off; turn on Pomodoro in Device Control and Data Access"
    }
  }
}
