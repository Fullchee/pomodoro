public import CoreGraphics

public enum SelfTestFailure: Equatable, Sendable, CustomStringConvertible {
  case noScreens
  case screenUncovered(index: Int)
  case tapOff

  public var description: String {
    switch self {
    case .noScreens: "No screens found"
    case .screenUncovered(let index): "Screen \(index + 1) is not covered by a lock window"
    case .tapOff: "Keyboard event tap is off; grant Accessibility to Pomodoro"
    }
  }
}

/// Checks a lock: every screen covered by a lock window, and the key tap on. Any failure is tamper trigger 7.
public enum SelfTest {
  public static func check(screens: [CGRect], shields: [CGRect], tapEnabled: Bool) -> [SelfTestFailure] {
    var failures: [SelfTestFailure] = screens.isEmpty ? [.noScreens] : []
    for (index, screen) in screens.enumerated() where !shields.contains(where: { $0.contains(screen) }) {
      failures.append(.screenUncovered(index: index))
    }
    if !tapEnabled { failures.append(.tapOff) }
    return failures
  }
}
