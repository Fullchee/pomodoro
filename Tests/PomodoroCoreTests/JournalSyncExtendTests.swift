import Foundation
import Testing

@testable import PomodoroCore

internal struct JournalSyncExtendTests {
  @Test
  internal func anExtensionRepostsTheClaimWithTheNewLength() throws {
    var sync = started()
    sync.openSectionExtended(minutes: 55, breakMinutes: 10)
    let calls = sync.due(at: kMorning)
    #expect(claims(calls).count == 1)
    let claim = try #require(claims(calls).first)
    #expect(claim.plannedMinutes == 55)
    #expect(claim.breakMinutes == 10)
    #expect(claim.endedAt == nil)
  }

  @Test
  internal func extensionsCountPerDayAndUploadAsEvents() throws {
    var sync = JournalSync()
    sync.extended(label: "Write", at: kMorning)
    sync.extended(label: "Write", at: minutes(30))
    #expect(sync.extensions(on: JournalDay.of(kMorning)) == 2)
    #expect(sync.extensions(on: "2999-01-01") == 0)
    let event = try #require(uploads(sync.due(at: kMorning)).first?.events.first)
    #expect(event.type == "extended")
    #expect(event.detail == "Write +30 min")
  }

  @Test
  internal func aNewDayStartsTheCountAgain() {
    var sync = JournalSync()
    sync.extended(label: "Write", at: kMorning)
    let nextDay = kMorning.addingTimeInterval(86_400)
    sync.extended(label: "Write", at: nextDay)
    #expect(sync.extensions(on: JournalDay.of(nextDay)) == 1)
  }

  @Test
  internal func movingTheClockBackLeavesNoExtensions() {
    var sync = JournalSync()
    sync.extended(label: "Write", at: kMorning.addingTimeInterval(86_400))
    #expect(sync.extensions(on: JournalDay.of(kMorning)) == Rules.extensionsPerDay)
  }
}
