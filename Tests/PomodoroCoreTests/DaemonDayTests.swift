import Foundation
import Testing

@testable import PomodoroCore

private let kDayPath = "/api/pomodoro/day/mac"

/// Another device's section at 2:00 AM Toronto, an hour before the harness's wall clock starts.
private let kPhoneDay = #"""
  {"day":"2027-01-15","sections":[{"clientId":"phone-1","device":"phone","task":"Read","label":"Phone",
  "plannedMinutes":25,"startedAt":"2027-01-15T07:00:00.000Z","endedAt":"2027-01-15T07:25:00.000Z",
  "outcome":"done"}],"events":[]}
  """#

@Suite
internal struct DaemonDayTests {
  private func today(_ daemon: Harness) async -> [String] {
    guard case .today(let sections) = await daemon.app(.today) else {
      Issue.record("today answered something else")
      return []
    }
    return sections.map(\.label)
  }

  private func noteDetails(_ daemon: Harness) throws -> [String] {
    try bodies(daemon.http, kUploadPath).flatMap { ($0["events"] as? [[String: Any]]) ?? [] }
      .filter { $0["type"] as? String == "standup-note" }
      .compactMap { $0["detail"] as? String }
  }

  @Test
  internal func onBreakTheJournalsDayJoinsThisMacs() async throws {
    let daemon = try await syncing()
    daemon.http.route(kDayPath, status: 200, body: kPhoneDay)
    await onBreak(daemon)
    #expect(await today(daemon) == ["Code"])
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: kDayPath).first?.url?.query() == "day=2027-01-15")
    #expect(await today(daemon) == ["Phone", "Code"])
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: kDayPath).count == 1)
  }

  @Test
  internal func outsideABreakTheDayIsNotRead() async throws {
    let daemon = try await syncing()
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: kDayPath).isEmpty)
  }

  @Test
  internal func aMissingDayEndpointNeverHoldsBackUploads() async throws {
    let daemon = try await syncing()
    daemon.http.route(kDayPath, status: 404, body: "")
    await onBreak(daemon)
    await daemon.service.deliver()
    _ = await daemon.app(.standupNote("Shipped"))
    await daemon.service.deliver()
    #expect(try noteDetails(daemon) == ["Shipped"])
    #expect(await today(daemon) == ["Code"])
  }

  @Test
  internal func aChangedStandupNoteGoesUpOnce() async throws {
    let daemon = try await syncing()
    for note in ["  Shipped the timeline\n", "Shipped the timeline", " ", "Shipped it"] {
      #expect(await daemon.app(.standupNote(note)) == .ok)
    }
    await daemon.service.deliver()
    #expect(try noteDetails(daemon) == ["Shipped the timeline", "Shipped it"])
  }

  @Test
  internal func theBreakLockStripesThePlansNextSection() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(.quiet)
    let plan = Plan(
      task: "Ship",
      sections: [PlannedSection(label: "Code", minutes: 10), PlannedSection(label: "Test", minutes: 25)]
    )
    _ = await daemon.cli(.plan(plan))
    daemon.fakeClock.advance(by: .seconds(600))
    let status = try #require(await daemon.poll(.quiet))
    var daemonView = DaemonView()
    daemonView.apply(.status(status), at: daemon.fakeClock.now)
    let upcoming = daemonView.upcoming(breakEndsAt: minutes(15))
    #expect(upcoming == DayLayout.Upcoming(label: "Test", task: "Ship", start: minutes(15), minutes: 25))
  }
}
