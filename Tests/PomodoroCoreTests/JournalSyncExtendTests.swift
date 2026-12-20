import Foundation
import Testing

@testable import PomodoroCore

internal struct JournalSyncExtendTests {
  @Test
  internal func anExtensionRepostsTheClaimWithTheNewLength() throws {
    var sync = started()
    record(.sectionExtended(label: "Write", minutes: 55, at: at(20)), in: &sync)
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
  internal func theEndedClaimCarriesTheBreakItGot() throws {
    var sync = started("Write", minutes: 25, autoStarted: false, at: kMorning)
    record(.sectionEnded(label: "Write", outcome: .missed, at: at(40)), in: &sync)
    record(.breakStarted(length: .minutes(10), at: at(40)), in: &sync)
    let claim = try #require(claims(sync.due(at: kMorning)).first)
    #expect(claim.endedAt != nil)
    #expect(claim.breakMinutes == 10)
  }

  @Test
  internal func anExtensionUploadsAsAnEvent() throws {
    var sync = JournalSync()
    sync.extended(label: "Write", at: kMorning)
    let event = try #require(uploads(sync.due(at: kMorning)).first?.events.first)
    #expect(event.type == "extended")
    #expect(event.detail == "Write +30 min")
  }
}
