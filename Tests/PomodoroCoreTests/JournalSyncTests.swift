import Foundation
@testable import PomodoroCore
import Testing

private func claims(_ calls: [JournalCall]) -> [NowClaim] {
  calls.compactMap { if case .claim(let claim) = $0 { claim } else { nil } }
}

private func uploads(_ calls: [JournalCall]) -> [(sections: [FinishedSection], events: [JournalEvent])] {
  calls.compactMap { if case .upload(let sections, let events) = $0 { (sections, events) } else { nil } }
}

private func started(
  _ label: String = "Write", minutes: Int = 25, autoStarted: Bool = false, at: Date = morning
) -> JournalSync {
  var sync = JournalSync()
  sync.planStarted(task: "Task")
  sync.sectionStarted(label: label, minutes: minutes, breakMinutes: 5, autoStarted: autoStarted, at: at)
  return sync
}

struct JournalSyncSectionTests {
  @Test func aStartClaimsTheTimeline() throws {
    let sync = started()
    let claim = try #require(claims(sync.due(at: morning)).first)
    #expect(claim.label == "Write")
    #expect(claim.plannedMinutes == 25)
    #expect(claim.breakMinutes == 5)
    #expect(claim.endedAt == nil)
    #expect(uploads(sync.due(at: morning)).isEmpty)
  }

  @Test func anEndUploadsTheSectionAndRepostsTheClaim() throws {
    var sync = started()
    sync.sectionEnded(outcome: .done, at: minutes(20))
    let calls = sync.due(at: minutes(20))
    let claim = try #require(claims(calls).first)
    #expect(claims(calls).count == 1)
    #expect(claim.endedAt == minutes(20))
    let section = try #require(uploads(calls).first?.sections.first)
    #expect(section.task == "Task")
    #expect(section.outcome == .done)
    #expect(section.actualMinutes == 20)
    #expect(section.clientID == claim.clientID)
    #expect(sync.history == [section])
  }

  @Test func sectionsOfOnePlanShareItsID() throws {
    var sync = started("A")
    sync.sectionEnded(outcome: .missed, at: minutes(25))
    sync.sectionStarted(label: "B", minutes: 20, breakMinutes: 5, autoStarted: false, at: minutes(30))
    sync.sectionEnded(outcome: .done, at: minutes(50))
    sync.planStarted(task: "Other")
    sync.sectionStarted(label: "C", minutes: 20, breakMinutes: 5, autoStarted: false, at: minutes(60))
    sync.sectionEnded(outcome: .done, at: minutes(80))
    let sections = sync.history
    #expect(sections.map(\.label) == ["A", "B", "C"])
    #expect(sections[0].planID == sections[1].planID)
    #expect(sections[1].planID != sections[2].planID)
    #expect(sections[2].task == "Other")
  }

  @Test func aSectionWithNoPlanIsItsOwnTask() {
    var sync = JournalSync()
    sync.sectionStarted(label: "Solo", minutes: 15, breakMinutes: 5, autoStarted: false, at: morning)
    sync.sectionEnded(outcome: .done, at: minutes(15))
    #expect(sync.history.first?.task == "Solo")
  }

  @Test func restedLeavesAnEvent() {
    var sync = started()
    sync.sectionEnded(outcome: .rested, at: minutes(10))
    #expect(sync.events.map(\.type) == ["rested"])
    #expect(sync.events.first?.detail == "Write")
  }

  @Test func anEndWithNothingOpenIsIgnored() {
    var sync = JournalSync()
    sync.sectionEnded(outcome: .done, at: morning)
    #expect(sync == JournalSync())
  }

  @Test func anEndBeforeTheStartIsClampedToTheStart() {
    var sync = started()
    sync.sectionEnded(outcome: .done, at: minutes(-1))
    #expect(sync.history.first?.endedAt == morning)
  }

  @Test func autoStartedClaimsWaitOutTheTakeoverWindow() throws {
    let sync = started(autoStarted: true)
    #expect(claims(sync.due(at: minutes(4))).isEmpty)
    let claim = try #require(claims(sync.due(at: minutes(5))).first)
    #expect(claim.sendAfter == minutes(5))
  }

  @Test func anEarlyEndOfAnAutoStartSendsAtOnce() throws {
    var sync = started(autoStarted: true)
    sync.sectionEnded(outcome: .rested, at: minutes(2))
    let claim = try #require(claims(sync.due(at: minutes(2))).first)
    #expect(claim.endedAt == minutes(2))
    #expect(sync.claims.count == 1)
  }

  @Test func aTakeoverForgetsTheAutoStart() {
    var sync = started("Untitled", autoStarted: true)
    sync.openSectionReplaced(at: minutes(2))
    #expect(sync.open == nil)
    #expect(sync.claims.isEmpty)
    #expect(sync.events.map(\.type) == ["auto-start-replaced"])
    var empty = JournalSync()
    empty.openSectionReplaced(at: morning)
    #expect(empty == JournalSync())
  }

  @Test func aNewBootForgetsTheOpenSection() {
    var sync = started()
    sync.forgetOpenSection()
    #expect(sync.open == nil)
    #expect(sync.plan == nil)
    sync.sectionEnded(outcome: .done, at: minutes(5))
    #expect(sync.history.isEmpty)
  }

  @Test func historyKeepsThirtyDays() {
    var sync = started(at: minutes(-31 * 24 * 60))
    sync.sectionEnded(outcome: .done, at: minutes(-31 * 24 * 60 + 20))
    sync.sectionStarted(label: "Now", minutes: 20, breakMinutes: 5, autoStarted: false, at: morning)
    sync.sectionEnded(outcome: .done, at: minutes(20))
    #expect(sync.history.map(\.label) == ["Now"])
    #expect(sync.sections.count == 2)
  }
}

struct JournalSyncQueueTests {
  @Test func dueOrdersClaimsThenUploadThenCheckIns() {
    var sync = started()
    sync.log("break", at: morning)
    sync.checkIn(score: 2, doing: "Write", at: morning)
    let calls = sync.due(at: morning)
    #expect(calls.count == 3)
    guard case .claim = calls[0], case .upload = calls[1], case .checkIn = calls[2] else {
      Issue.record("unexpected order: \(calls)")
      return
    }
  }

  @Test func uploadsGoInBatchesOf500() {
    var sync = JournalSync()
    for index in 0..<600 { sync.log("break", detail: "\(index)", at: morning) }
    let upload = uploads(sync.due(at: morning)).first
    #expect(upload?.events.count == 500)
    #expect(upload?.events.first?.detail == "0")
  }

  @Test func queuesDropTheOldestPastTheLimit() {
    var sync = JournalSync()
    for index in 0..<(JournalSync.queueLimit + 5) { sync.log("break", detail: "\(index)", at: morning) }
    #expect(sync.events.count == JournalSync.queueLimit)
    #expect(sync.events.first?.detail == "5")
  }

  @Test func sentAndRejectedLeaveTheQueue() throws {
    var sync = started()
    sync.sectionEnded(outcome: .done, at: minutes(20))
    sync.log("break", at: minutes(20))
    sync.checkIn(score: 5, doing: "Write", at: minutes(21))
    let calls = sync.due(at: minutes(21))
    for call in calls { sync.finished(call, .retry) }
    #expect(sync.due(at: minutes(21)) == calls)
    sync.finished(calls[0], .sent)
    sync.finished(calls[1], .rejected)
    sync.finished(calls[2], .sent)
    sync.finished(.busy(day: "2027-01-15"), .sent)
    #expect(sync.due(at: minutes(21)).isEmpty)
    #expect(sync.history.count == 1)
  }

  @Test func aNewerClaimReplacesOneStillWaiting() {
    var sync = started()
    let first = claims(sync.due(at: morning))[0]
    sync.sectionEnded(outcome: .done, at: minutes(10))
    // The start claim went out while the end was queued; finishing it must not drop the end.
    sync.finished(.claim(first), .sent)
    #expect(claims(sync.due(at: minutes(10))).map(\.endedAt) == [minutes(10)])
  }
}

struct JournalSyncCheckInTests {
  @Test func dueOncePerInterval() {
    var sync = JournalSync()
    #expect(sync.checkInDue(at: morning, intervalHours: 2))
    sync.checkIn(score: 7, doing: "Write", at: morning)
    #expect(!sync.checkInDue(at: minutes(119), intervalHours: 2))
    #expect(sync.checkInDue(at: minutes(120), intervalHours: 2))
  }

  @Test func skippingAlsoWaitsTheInterval() {
    var sync = JournalSync()
    sync.skipCheckIn(at: morning)
    #expect(!sync.checkInDue(at: minutes(60), intervalHours: 2))
    #expect(sync.checkIns.isEmpty)
    #expect(sync.newestCheckIn == nil)
  }

  @Test func aClockMovedBackDoesNotHideThePicker() {
    var sync = JournalSync()
    sync.skipCheckIn(at: morning)
    #expect(sync.checkInDue(at: minutes(-10), intervalHours: 2))
  }

  @Test func theZoneIsTodaysNewest() {
    var sync = JournalSync()
    #expect(sync.zone(on: "2027-01-15") == nil)
    sync.checkIn(score: 2, doing: "Write", at: morning)
    sync.checkIn(score: 4, doing: "Write", at: minutes(150))
    #expect(sync.zone(on: "2027-01-15") == .rain)
    #expect(sync.zone(on: "2027-01-16") == nil)
    #expect(sync.checkIns.map(\.score) == [2, 4])
  }
}
