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
  internal func anEditChangedWhileSendingStaysForTheNextPass() {
    var sync = JournalSync()
    var code = section("Code", at: 0)
    sync.save(code)
    let sent = sync.due(at: kMorning)
    code.label = "Review"
    sync.save(code)
    for call in sent { sync.finished(call, .sent) }
    #expect(sync.edits == [.saved(code, planID: nil)])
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
