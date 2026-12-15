import Foundation
import Testing

@testable import PomodoroCore

/// `minutes(360)` is 9:00 AM in Toronto on 2027-01-15.
@Suite
internal struct JournalDayCacheTests {
  private static let today = "2027-01-15"
  private static let start = MonotonicInstant(nanoseconds: 0)

  private static func section(_ label: String, id: String, at start: Double) -> DaySection {
    DaySection(
      clientID: id,
      task: "Ship",
      label: label,
      plannedMinutes: 25,
      startedAt: minutes(start),
      endedAt: minutes(start + 25),
      outcome: .done
    )
  }

  private static func labels(_ cache: JournalDayCache, edits: [SectionEdit] = []) -> [String] {
    cache.sections(local: [], edits: edits, day: today).map(\.label)
  }

  @Test
  internal func refreshesWhenNeverAskedThenOncePerInterval() {
    var cache = JournalDayCache()
    #expect(cache.needsRefresh(at: Self.start))
    cache.asked(at: Self.start)
    #expect(!cache.needsRefresh(at: Self.start + DaemonService.busyRefresh - .seconds(1)))
    #expect(cache.needsRefresh(at: Self.start + DaemonService.busyRefresh))
  }

  @Test
  internal func askingKeepsTheLastAnswerUntilTheNextOne() {
    var cache = JournalDayCache()
    cache.asked(at: Self.start)
    cache.answered([Self.section("Phone", id: "p", at: 400)])
    cache.asked(at: Self.start + DaemonService.busyRefresh)
    #expect(Self.labels(cache) == ["Phone"])
    cache.answered([Self.section("Tablet", id: "t", at: 400)])
    #expect(Self.labels(cache) == ["Tablet"])
  }

  @Test
  internal func pendingEditsWinOverTheAnswerAndOtherDaysDrop() {
    var cache = JournalDayCache()
    cache.answered([Self.section("Phone", id: "p", at: 400), Self.section("Old", id: "o", at: 380)])
    let moved = Self.section("Yesterday", id: "o", at: -200)
    let renamed = Self.section("Renamed", id: "p", at: 400)
    let edits: [SectionEdit] = [.saved(renamed, planID: nil), .saved(moved, planID: nil)]
    #expect(Self.labels(cache, edits: edits) == ["Renamed"])
    #expect(Self.labels(cache, edits: [.deleted(clientID: "p")]) == ["Old"])
  }

  @Test
  internal func thisMacsCopyWinsOverTheAnswer() {
    let local = FinishedSection(
      clientID: UUID(),
      planID: UUID(),
      task: "Ship",
      label: "Mac",
      plannedMinutes: 25,
      startedAt: minutes(360),
      endedAt: minutes(385),
      outcome: .done
    )
    var cache = JournalDayCache()
    cache.answered([Self.section("Journal", id: local.clientID.wireID, at: 360)])
    #expect(cache.sections(local: [local], edits: [], day: Self.today).map(\.label) == ["Mac"])
  }

  @Test
  internal func anUploadedSaveOutlivesTheStaleAnswer() {
    var cache = JournalDayCache()
    cache.answered([Self.section("Phone", id: "p", at: 400)])
    cache.edited(.saved(Self.section("Renamed", id: "p", at: 400), planID: nil))
    cache.edited(.saved(Self.section("Added", id: "a", at: 300), planID: nil))
    #expect(Self.labels(cache) == ["Added", "Renamed"])
  }

  @Test
  internal func anUploadedDeleteOutlivesTheStaleAnswer() {
    var cache = JournalDayCache()
    cache.answered([Self.section("Phone", id: "p", at: 400)])
    cache.edited(.deleted(clientID: "p"))
    #expect(Self.labels(cache).isEmpty)
  }
}
