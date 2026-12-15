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

internal func started(_ label: String, minutes: Int, autoStarted: Bool, at: Date) -> JournalSync {
  var sync = JournalSync()
  sync.planStarted(task: "Task")
  sync.record(
    .sectionStarted(label: label, minutes: minutes, at: instant(at)),
    autoStarted: autoStarted,
    call: nil,
    wall: journalWall
  )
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
  sync.record(event, autoStarted: false, call: nil, wall: journalWall)
}
