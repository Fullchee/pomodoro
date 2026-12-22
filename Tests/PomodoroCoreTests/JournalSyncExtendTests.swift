import Foundation
import Testing

@testable import PomodoroCore

internal struct JournalSyncExtendTests {
  @Test
  internal func anExtensionRepostsTheClaimWithTheNewLength() throws {
    var timeline = Timeline()
    var sync = JournalSync()
    record(try timeline.start(.single(label: "Write", minutes: 25), at: at(0)), in: &sync)
    record(try timeline.extend(at: at(20)), in: &sync)
    let calls = sync.due(at: kMorning)
    #expect(claims(calls).count == 1)
    let claim = try #require(claims(calls).first)
    #expect(claim.plannedMinutes == 55)
    #expect(claim.breakMinutes == Rules.longBreakMinutes)
    #expect(claim.endedAt == nil)
  }

  @Test
  internal func aClaimNamesTheBreakItsLengthEarns() {
    let sync = started("Write", minutes: 45, autoStarted: false, at: kMorning)
    #expect(claims(sync.due(at: kMorning)).first?.breakMinutes == Rules.mediumBreakMinutes)
  }

  @Test
  internal func anExtensionThatEndsItsBreakClaimsTheLongBreakUnderTheSamePlan() throws {
    var timeline = Timeline()
    var sync = JournalSync()
    let plan = Plan(task: "Task", sections: [PlannedSection(label: "Write", minutes: 25)])
    record(try timeline.start(plan, at: at(0)), in: &sync)
    record(timeline.catchUp(MacReading(now: at(25))), in: &sync)
    record(try timeline.extend(at: at(26)), in: &sync)
    let claim = try #require(claims(sync.due(at: kMorning)).last)
    #expect(claim.plannedMinutes == Rules.extensionMinutes)
    #expect(claim.breakMinutes == Rules.longBreakMinutes)
    record(timeline.catchUp(MacReading(now: at(56))), in: &sync)
    #expect(sync.history.map(\.task) == ["Task", "Task"])
    #expect(Set(sync.history.map(\.planID)).count == 1)
  }

  @Test
  internal func theEndedClaimCarriesTheBreakItGot() throws {
    var sync = started("Write", minutes: 25, autoStarted: false, at: kMorning)
    record(.sectionEnded(label: "Write", outcome: .missed, at: at(40)), in: &sync)
    record(.breakStarted(length: .minutes(10), at: at(40)), in: &sync)
    let claim = try #require(claims(sync.due(at: kMorning)).first)
    #expect(claim.endedAt != nil)
    #expect(claim.breakMinutes == 10)
  }

  @Test
  internal func theEndedClaimCarriesItsBreakWhenTheWallClockMovesBetweenEvents() throws {
    var sync = started("Write", minutes: 25, autoStarted: false, at: kMorning)
    record(.sectionEnded(label: "Write", outcome: .missed, at: at(40)), in: &sync)
    // The daemon reads the wall clock again for each event, so the same instant maps a little later.
    sync.record(.breakStarted(length: .minutes(10), at: at(40)), call: nil) { instant in
      journalWall(instant).addingTimeInterval(0.001)
    }
    #expect(try #require(claims(sync.due(at: kMorning)).first).breakMinutes == 10)
  }

  @Test
  internal func anExtensionSpendsTheAllowanceAndUploadsAsAnEvent() throws {
    var timeline = Timeline()
    var sync = JournalSync()
    record(try timeline.start(.single(label: "Write", minutes: 25), at: at(0)), in: &sync)
    record(try timeline.extend(at: at(20)), in: &sync)
    #expect(sync.extensions.left(at: journalWall(at(20))) == Rules.extensionsPerDay - 1)
    let events = try #require(uploads(sync.due(at: kMorning)).first?.events)
    #expect(events.map(\.type) == ["extended"])
    #expect(events.map(\.detail) == ["Write +30 min"])
    #expect(events.map(\.at) == [journalWall(at(20))])
  }
}
