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
    #expect(claim.breakMinutes == Rules.breakMinutes)
    #expect(claim.endedAt == nil)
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
