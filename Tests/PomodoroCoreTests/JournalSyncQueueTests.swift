import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct JournalSyncQueueTests {
  @Test
  internal func dueOrdersClaimsThenUploadThenCheckIns() {
    var sync = started()
    sync.log("break", detail: "", at: kMorning)
    sync.checkIn(score: 2, doing: "Write", at: kMorning)
    let calls = sync.due(at: kMorning)
    #expect(calls.count == 3)
    guard case .claim = calls[0], case .upload = calls[1], case .checkIn = calls[2] else {
      Issue.record("unexpected order: \(calls)")
      return
    }
  }

  @Test
  internal func uploadsGoInBatchesOf500() {
    var sync = JournalSync()
    for index in 0..<600 { sync.log("break", detail: "\(index)", at: kMorning) }
    let upload = uploads(sync.due(at: kMorning)).first
    #expect(upload?.events.count == 500)
    #expect(upload?.events.first?.detail == "0")
  }

  @Test
  internal func queuesDropTheOldestPastTheLimit() {
    var sync = JournalSync()
    for index in 0..<(JournalSync.queueLimit + 5) { sync.log("break", detail: "\(index)", at: kMorning) }
    #expect(sync.events.count == JournalSync.queueLimit)
    #expect(sync.events.first?.detail == "5")
  }

  @Test
  internal func sentAndRejectedLeaveTheQueue() {
    var sync = started()
    record(.sectionEnded(label: "Write", outcome: .done, breakMinutes: 5, at: at(20)), in: &sync)
    sync.log("break", detail: "", at: minutes(20))
    sync.checkIn(score: 5, doing: "Write", at: minutes(21))
    let calls = sync.due(at: minutes(21))
    for call in calls { sync.finished(call, .retry) }
    #expect(sync.due(at: minutes(21)) == calls)
    sync.finished(calls[0], .sent)
    sync.finished(calls[1], .rejected)
    sync.finished(calls[2], .sent)
    sync.finished(.day("2027-01-15"), .sent)
    #expect(sync.due(at: minutes(21)).isEmpty)
    #expect(sync.history.count == 1)
  }

  @Test
  internal func aNewerClaimReplacesOneStillWaiting() {
    var sync = started()
    let first = claims(sync.due(at: kMorning))[0]
    record(.sectionEnded(label: "Write", outcome: .done, breakMinutes: 5, at: at(10)), in: &sync)
    // The start claim went out while the end was queued; finishing it must not drop the end.
    sync.finished(.claim(first), .sent)
    #expect(claims(sync.due(at: minutes(10))).map(\.endedAt) == [minutes(10)])
  }
}
