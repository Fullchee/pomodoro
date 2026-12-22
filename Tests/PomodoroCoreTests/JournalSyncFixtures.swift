import Foundation
import Testing

@testable import PomodoroCore

internal func claims(_ calls: [JournalCall]) -> [NowClaim] {
  calls.compactMap { if case .claim(let claim) = $0 { claim } else { nil } }
}

internal func uploads(_ calls: [JournalCall]) -> [(sections: [FinishedSection], events: [JournalEvent])] {
  calls.compactMap { if case .upload(let sections, let events) = $0 { (sections, events) } else { nil } }
}

private let kSectionMinutes = 25

internal func started() -> JournalSync {
  started("Write", minutes: kSectionMinutes, autoStarted: false, at: kMorning)
}

/// A queue that heard a real Timeline start a one-section plan for "Task".
internal func started(_ label: String, minutes: Int, autoStarted: Bool, at: Date) -> JournalSync {
  let plan = Plan(task: "Task", sections: [PlannedSection(label: label, minutes: minutes)])
  var timeline = Timeline()
  guard let events = try? timeline.start(plan, at: instant(at), autoStarted: autoStarted) else {
    preconditionFailure("the fixture plan is valid and the timeline is idle")
  }
  var sync = JournalSync()
  record(events, in: &sync)
  return sync
}

/// The fixtures' clocks line up: the zero instant is `kMorning`, so `journalWall(at(n)) == minutes(n)`.
internal func journalWall(_ instant: MonotonicInstant) -> Date {
  kMorning.addingTimeInterval(Double(instant.nanoseconds) / Double(TimeUnits.nanosecondsPerSecond))
}

private func instant(_ date: Date) -> MonotonicInstant {
  at(date.timeIntervalSince(kMorning) / Double(TimeUnits.secondsPerMinute))
}

/// Records a Timeline event the way the daemon does, with the fixtures' clock and no call.
internal func record(_ event: TimelineEvent, in sync: inout JournalSync) {
  sync.record(event, call: nil, wall: journalWall)
}

internal func record(_ events: [TimelineEvent], in sync: inout JournalSync) {
  for event in events { record(event, in: &sync) }
}
