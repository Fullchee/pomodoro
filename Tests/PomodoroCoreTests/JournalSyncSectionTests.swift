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
    record(.relabeled(from: "Write", to: "Edit", at: at(1)), in: &sync)
    #expect(sync.claims.map(\.label) == ["Edit"])
    #expect(sync.events.map(\.type) == ["relabeled"])
    #expect(sync.events.first?.detail == "Write → Edit")
    #expect(sync.events.first?.at == minutes(1))
  }

  @Test
  internal func anEndUploadsTheSectionAndRepostsTheClaim() throws {
    var sync = started()
    record(.sectionEnded(label: "", outcome: .done, breakMinutes: 5, at: at(20)), in: &sync)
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
    record(.sectionEnded(label: "", outcome: .missed, breakMinutes: 5, at: at(25)), in: &sync)
    record(.sectionStarted(label: "B", length: SectionLength(minutes: 20, breakMinutes: 5), at: at(30)), in: &sync)
    record(.sectionEnded(label: "", outcome: .done, breakMinutes: 5, at: at(50)), in: &sync)
    record(.planStarted(task: "Other", at: at(60)), in: &sync)
    record(.sectionStarted(label: "C", length: SectionLength(minutes: 20, breakMinutes: 5), at: at(60)), in: &sync)
    record(.sectionEnded(label: "", outcome: .done, breakMinutes: 5, at: at(80)), in: &sync)
    let sections = sync.history
    #expect(sections.map(\.label) == ["A", "B", "C"])
    #expect(sections[0].planID == sections[1].planID)
    #expect(sections[1].planID != sections[2].planID)
    #expect(sections[2].task == "Other")
  }

  @Test
  internal func aSectionWithNoPlanIsItsOwnTask() {
    var sync = JournalSync()
    record(.sectionStarted(label: "Solo", length: SectionLength(minutes: 15, breakMinutes: 5), at: at(0)), in: &sync)
    record(.sectionEnded(label: "", outcome: .done, breakMinutes: 5, at: at(15)), in: &sync)
    #expect(sync.history.first?.task == "Solo")
  }

  @Test
  internal func restedLeavesAnEvent() {
    var sync = started()
    record(.sectionEnded(label: "", outcome: .rested, breakMinutes: nil, at: at(10)), in: &sync)
    #expect(sync.events.map(\.type) == ["rested"])
    #expect(sync.events.first?.detail == "Write")
  }

  @Test
  internal func anEndWithNothingOpenIsIgnored() {
    var sync = JournalSync()
    record(.sectionEnded(label: "", outcome: .done, breakMinutes: 5, at: at(0)), in: &sync)
    #expect(sync == JournalSync())
  }

  @Test
  internal func anEndBeforeTheStartIsClampedToTheStart() {
    var sync = started()
    record(.sectionEnded(label: "", outcome: .done, breakMinutes: 5, at: at(-1)), in: &sync)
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
    record(.sectionEnded(label: "", outcome: .rested, breakMinutes: nil, at: at(2)), in: &sync)
    let claim = try #require(claims(sync.due(at: minutes(2))).first)
    #expect(claim.endedAt == minutes(2))
    #expect(sync.claims.count == 1)
  }

  @Test
  internal func aTakeoverForgetsTheAutoStart() {
    var sync = started("Untitled", minutes: 25, autoStarted: true, at: kMorning)
    record(.autoStartReplaced(label: "Untitled", at: at(2)), in: &sync)
    #expect(sync.open == nil)
    #expect(sync.claims.isEmpty)
    #expect(sync.events.map(\.type) == ["auto-start-replaced"])
    var empty = JournalSync()
    record(.autoStartReplaced(label: "Untitled", at: at(0)), in: &empty)
    #expect(empty == JournalSync())
  }

  @Test
  internal func aTakeoverGoesUpUnderItsOwnPlanAtOnce() throws {
    var timeline = Timeline()
    var sync = JournalSync()
    record(try timeline.start(.single(label: "Untitled"), at: at(0), autoStarted: true), in: &sync)
    let plan = Plan(task: "Spec", sections: [PlannedSection(label: "Draft", minutes: 40)])
    record(try timeline.start(plan, at: at(2)), in: &sync)
    #expect(claims(sync.due(at: minutes(2))).map(\.label) == ["Draft"])
    record(try timeline.finishSection(at: at(20)), in: &sync)
    #expect(sync.history.map(\.task) == ["Spec"])
  }

  @Test
  internal func aNewBootForgetsTheOpenSection() {
    var sync = started()
    sync.forgetOpenSection()
    #expect(sync.open == nil)
    #expect(sync.plan == nil)
    record(.sectionEnded(label: "", outcome: .done, breakMinutes: 5, at: at(5)), in: &sync)
    #expect(sync.history.isEmpty)
  }

  @Test
  internal func historyKeepsThirtyDays() {
    var sync = started("Write", minutes: 25, autoStarted: false, at: minutes(-31 * 24 * 60))
    record(.sectionEnded(label: "", outcome: .done, breakMinutes: 5, at: at(-31 * 24 * 60 + 20)), in: &sync)
    record(.sectionStarted(label: "Now", length: SectionLength(minutes: 20, breakMinutes: 5), at: at(0)), in: &sync)
    record(.sectionEnded(label: "", outcome: .done, breakMinutes: 5, at: at(20)), in: &sync)
    #expect(sync.history.map(\.label) == ["Now"])
    #expect(sync.sections.count == 2)
  }
}
