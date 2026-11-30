import Foundation
import Testing

@testable import PomodoroCore

internal struct JournalSyncSectionTests {
  @Test
  internal func aStartClaimsTheTimeline() throws {
    let sync = started()
    let claim = try #require(claims(sync.due(at: kMorning)).first)
    #expect(claim.label == "Write")
    #expect(claim.plannedMinutes == 25)
    #expect(claim.breakMinutes == 5)
    #expect(claim.endedAt == nil)
    #expect(uploads(sync.due(at: kMorning)).isEmpty)
  }

  @Test
  internal func aRenameUpdatesTheWaitingClaim() {
    var sync = started("Write", minutes: 25, autoStarted: true, at: kMorning)
    sync.relabelOpenSection("Edit")
    #expect(sync.claims.map(\.label) == ["Edit"])
  }

  @Test
  internal func anEndUploadsTheSectionAndRepostsTheClaim() throws {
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

  @Test
  internal func sectionsOfOnePlanShareItsID() {
    var sync = started("A", minutes: 25, autoStarted: false, at: kMorning)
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

  @Test
  internal func aSectionWithNoPlanIsItsOwnTask() {
    var sync = JournalSync()
    sync.sectionStarted(label: "Solo", minutes: 15, breakMinutes: 5, autoStarted: false, at: kMorning)
    sync.sectionEnded(outcome: .done, at: minutes(15))
    #expect(sync.history.first?.task == "Solo")
  }

  @Test
  internal func restedLeavesAnEvent() {
    var sync = started()
    sync.sectionEnded(outcome: .rested, at: minutes(10))
    #expect(sync.events.map(\.type) == ["rested"])
    #expect(sync.events.first?.detail == "Write")
  }

  @Test
  internal func anEndWithNothingOpenIsIgnored() {
    var sync = JournalSync()
    sync.sectionEnded(outcome: .done, at: kMorning)
    #expect(sync == JournalSync())
  }

  @Test
  internal func anEndBeforeTheStartIsClampedToTheStart() {
    var sync = started()
    sync.sectionEnded(outcome: .done, at: minutes(-1))
    #expect(sync.history.first?.endedAt == kMorning)
  }

  @Test
  internal func autoStartedClaimsWaitOutTheTakeoverWindow() throws {
    let sync = started("Write", minutes: 25, autoStarted: true, at: kMorning)
    #expect(claims(sync.due(at: minutes(4))).isEmpty)
    let claim = try #require(claims(sync.due(at: minutes(5))).first)
    #expect(claim.sendAfter == minutes(5))
  }

  @Test
  internal func anEarlyEndOfAnAutoStartSendsAtOnce() throws {
    var sync = started("Write", minutes: 25, autoStarted: true, at: kMorning)
    sync.sectionEnded(outcome: .rested, at: minutes(2))
    let claim = try #require(claims(sync.due(at: minutes(2))).first)
    #expect(claim.endedAt == minutes(2))
    #expect(sync.claims.count == 1)
  }

  @Test
  internal func aTakeoverForgetsTheAutoStart() {
    var sync = started("Untitled", minutes: 25, autoStarted: true, at: kMorning)
    sync.openSectionReplaced(at: minutes(2))
    #expect(sync.open == nil)
    #expect(sync.claims.isEmpty)
    #expect(sync.events.map(\.type) == ["auto-start-replaced"])
    var empty = JournalSync()
    empty.openSectionReplaced(at: kMorning)
    #expect(empty == JournalSync())
  }

  @Test
  internal func aNewBootForgetsTheOpenSection() {
    var sync = started()
    sync.forgetOpenSection()
    #expect(sync.open == nil)
    #expect(sync.plan == nil)
    sync.sectionEnded(outcome: .done, at: minutes(5))
    #expect(sync.history.isEmpty)
  }

  @Test
  internal func historyKeepsThirtyDays() {
    var sync = started("Write", minutes: 25, autoStarted: false, at: minutes(-31 * 24 * 60))
    sync.sectionEnded(outcome: .done, at: minutes(-31 * 24 * 60 + 20))
    sync.sectionStarted(label: "Now", minutes: 20, breakMinutes: 5, autoStarted: false, at: kMorning)
    sync.sectionEnded(outcome: .done, at: minutes(20))
    #expect(sync.history.map(\.label) == ["Now"])
    #expect(sync.sections.count == 2)
  }
}
