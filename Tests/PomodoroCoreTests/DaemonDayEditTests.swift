import Foundation
import Testing

@testable import PomodoroCore

private let kSectionsPath = "/api/pomodoro/sections/mac"

private let kDayPath = "/api/pomodoro/day/mac"

/// The phone's section at 2:00 AM Toronto, an hour before the harness's wall clock starts.
private let kPhoneDay = #"""
  {"day":"2027-01-15","sections":[{"clientId":"phone-1","device":"phone","task":"Read","label":"Phone",
  "plannedMinutes":25,"startedAt":"2027-01-15T07:00:00.000Z","endedAt":"2027-01-15T07:25:00.000Z",
  "outcome":"done"}],"events":[]}
  """#

@Suite
internal struct DaemonDayEditTests {
  private func labels(_ response: DaemonResponse) -> [String] {
    guard case .today(let sections) = response else {
      Issue.record("expected today, got \(response)")
      return []
    }
    return sections.map(\.label)
  }

  private func today(_ daemon: Harness) async -> [DaySection] {
    guard case .today(let sections) = await daemon.app(.today) else {
      Issue.record("today answered something else")
      return []
    }
    return sections
  }

  private func edits(_ daemon: Harness) throws -> [[String: Any]] {
    try bodies(daemon.http, kSectionsPath)
  }

  @Test
  internal func anAddedSectionShowsAtOnceAndGoesToTheJournal() async throws {
    let daemon = try await syncing()
    await onBreak(daemon)
    let added = DaySection.added(task: "", label: "Standup", startedAt: minutes(-30), endedAt: minutes(-15))
    #expect(labels(await daemon.app(.saveSection(added))) == ["Standup", "Code"])
    await daemon.service.deliver()
    let saved = try #require(try edits(daemon).first?["saved"] as? [[String: Any]])
    #expect(saved.map { $0["label"] as? String } == ["Standup"])
    #expect(saved.first?["focusPlanId"] == nil)
    // The Worker's floor: a 15-minute section added by hand is planned for 15.
    #expect(saved.first?["plannedMinutes"] as? Int == 15)
  }

  @Test
  internal func anEditToThisMacsSectionChangesItsUploadAndKeepsItsPlan() async throws {
    let daemon = try await syncing()
    await onBreak(daemon)
    var code = try #require(await today(daemon).first)
    code.label = "Review"
    code.startedAt = minutes(2)
    #expect(labels(await daemon.app(.saveSection(code))) == ["Review"])
    await daemon.service.deliver()
    let uploaded = try bodies(daemon.http, kUploadPath).flatMap { ($0["sections"] as? [[String: Any]]) ?? [] }
    #expect(uploaded.map { $0["label"] as? String } == ["Review"])
    let saved = try #require(try edits(daemon).first?["saved"] as? [[String: Any]])
    #expect(saved.first?["focusPlanId"] as? String == uploaded.first?["focusPlanId"] as? String)
  }

  @Test
  internal func aDeletedSectionLeavesTheDayAndNeverUploads() async throws {
    let daemon = try await syncing()
    daemon.http.route(kDayPath, status: 200, body: kPhoneDay)
    await onBreak(daemon)
    let code = try #require(await today(daemon).first)
    #expect(labels(await daemon.app(.deleteSection(clientID: code.clientID))).isEmpty)
    await daemon.service.deliver()
    #expect(await today(daemon).map(\.label) == ["Phone"])
    #expect(labels(await daemon.app(.deleteSection(clientID: "phone-1"))).isEmpty)
    await daemon.service.deliver()
    let deleted = try edits(daemon).flatMap { ($0["deleted"] as? [String]) ?? [] }
    #expect(deleted == [code.clientID, "phone-1"])
    let uploaded = try bodies(daemon.http, kUploadPath).flatMap { ($0["sections"] as? [[String: Any]]) ?? [] }
    #expect(uploaded.isEmpty)
  }

  @Test
  internal func aSectionMustHaveALabelAndFitInTodaysPast() async throws {
    let daemon = try await syncing()
    await onBreak(daemon)
    let cases = [
      DaySection.added(task: "", label: "  ", startedAt: minutes(-30), endedAt: minutes(-15)),
      DaySection.added(task: "", label: "Later", startedAt: minutes(-5), endedAt: minutes(30)),
      DaySection.added(task: "", label: "Yesterday", startedAt: minutes(-240), endedAt: minutes(-200)),
      DaySection.added(task: "", label: "Backwards", startedAt: minutes(-15), endedAt: minutes(-30)),
    ]
    for section in cases {
      guard case .failure(.invalidSection) = await daemon.app(.saveSection(section)) else {
        Issue.record("\(section.label) was saved")
        continue
      }
    }
    #expect(await today(daemon).map(\.label) == ["Code"])
  }
}
