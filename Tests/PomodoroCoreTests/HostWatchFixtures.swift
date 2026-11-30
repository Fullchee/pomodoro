import Foundation
import Testing

@testable import PomodoroCore

private let kNanosecondsPerSecond: Int64 = 1_000_000_000

internal func seconds(_ value: Int) -> MonotonicInstant {
  MonotonicInstant(nanoseconds: Int64(value) * kNanosecondsPerSecond)
}
