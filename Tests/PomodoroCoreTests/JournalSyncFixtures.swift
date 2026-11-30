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

private let kBreakMinutes = 5

internal func started() -> JournalSync {
  started("Write", minutes: kSectionMinutes, autoStarted: false, at: kMorning)
}

internal func started(_ label: String, minutes: Int, autoStarted: Bool, at: Date) -> JournalSync {
  var sync = JournalSync()
  sync.planStarted(task: "Task")
  sync.sectionStarted(label: label, minutes: minutes, breakMinutes: kBreakMinutes, autoStarted: autoStarted, at: at)
  return sync
}
