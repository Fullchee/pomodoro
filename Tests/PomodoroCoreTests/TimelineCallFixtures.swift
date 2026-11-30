import PomodoroCore
import Testing

private let kNanosecondsPerMinute = 60_000_000_000.0

private let kWorkingMinutes = 20

internal func at(_ minutes: Double) -> MonotonicInstant {
  MonotonicInstant(nanoseconds: Int64(minutes * kNanosecondsPerMinute))
}

internal func working() throws -> Timeline {
  try working(minutes: kWorkingMinutes, autoStarted: false)
}

internal func working(minutes: Int, autoStarted: Bool) throws -> Timeline {
  var timeline = Timeline()
  _ = try timeline.start(.single(minutes: minutes, label: "Code"), at: at(0), autoStarted: autoStarted)
  return timeline
}

internal func breakOf(_ timeline: Timeline) -> ActiveBreak? {
  if case .onBreak(let rest) = timeline.state { rest } else { nil }
}
