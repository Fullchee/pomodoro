import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct JournalSyncEditTests {
  private func section(_ label: String, at start: Double) -> DaySection {
    DaySection.added(task: "", label: label, startedAt: minutes(start), endedAt: minutes(start + 10))
  }

  @Test
  internal func waitingEditsOverrideTheJournalsAnswerInOrder() {
    let phone = section("Phone", at: 0)
    var moved = phone
    moved.label = "Moved"
    moved.startedAt = minutes(30)
    let added = section("Added", at: 10)
    let edits: [SectionEdit] = [
      .saved(moved, planID: nil), .saved(added, planID: nil), .deleted(clientID: "gone"),
    ]
    let gone = DaySection.added(task: "", label: "Gone", startedAt: minutes(5), endedAt: minutes(6))
    var withGone = gone
    withGone.clientID = "gone"
    #expect(SectionEdit.apply(edits, to: [phone, withGone]).map(\.label) == ["Added", "Moved"])
  }

  @Test
  internal func anEditChangedWhileSendingStaysForTheNextPass() throws {
    var sync = JournalSync()
    var code = section("Code", at: 0)
    _ = try sync.save(code, now: minutes(60))
    let sent = sync.due(at: minutes(60))
    code.label = "Review"
    _ = try sync.save(code, now: minutes(60))
    for call in sent { sync.finished(call, .sent) }
    #expect(sync.edits == [.saved(code, planID: nil)])
  }

  @Test
  internal func aSavedSectionIsTrimmedAndTheQueuedEditIsReturned() throws {
    var sync = started()
    record(.sectionEnded(label: "", outcome: .done, at: at(20)), in: &sync)
    var own = try #require(sync.history.first.map(DaySection.init))
    own.label = "  Review "
    own.task = " PR\n"
    let edit = try sync.save(own, now: minutes(30))
    own.label = "Review"
    own.task = "PR"
    #expect(edit == .saved(own, planID: sync.history.first?.planID))
    #expect(sync.edits == [edit])
    #expect(sync.history.map(\.label) == ["Review"])
  }

  @Test
  internal func aSectionMustHaveALabelAndFitInTodaysPast() {
    let cases = [
      DaySection.added(task: "", label: "  ", startedAt: minutes(-30), endedAt: minutes(-15)),
      DaySection.added(task: "", label: "Later", startedAt: minutes(-5), endedAt: minutes(30)),
      DaySection.added(task: "", label: "Yesterday", startedAt: minutes(-240), endedAt: minutes(-200)),
      DaySection.added(task: "", label: "Backwards", startedAt: minutes(-15), endedAt: minutes(-30)),
    ]
    var sync = JournalSync()
    for section in cases {
      #expect(throws: DaemonError.self, "\(section.label) was saved") {
        try sync.save(section, now: kMorning)
      }
    }
    #expect(sync.edits.isEmpty)
  }

  @Test
  internal func aDeleteReturnsTheQueuedEdit() {
    var sync = JournalSync()
    #expect(sync.delete(clientID: "phone-1") == .deleted(clientID: "phone-1"))
    #expect(sync.edits == [.deleted(clientID: "phone-1")])
  }

  @Test
  internal func aSaveFromBeforeEditsStillLoads() throws {
    let old = try JSONEncoder().encode(started())
    var object = try #require(try JSONSerialization.jsonObject(with: old) as? [String: Any])
    object["savedEdits"] = nil
    let data = try JSONSerialization.data(withJSONObject: object)
    let sync = try JSONDecoder().decode(JournalSync.self, from: data)
    #expect(sync.edits.isEmpty)
  }
}
