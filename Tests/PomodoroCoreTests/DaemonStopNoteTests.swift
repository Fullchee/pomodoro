import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct DaemonStopNoteTests {
  @Test
  internal func theStopNoteGoesToTheJournalWithItsSession() async throws {
    let daemon = try await syncing()
    _ = await daemon.poll(.quiet)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    #expect(await daemon.app(.setStopNote("Parser half done")) == .ok)
    _ = await daemon.cli(.done)
    await daemon.service.deliver()
    let events = try bodies(daemon.http, kUploadPath).flatMap { ($0["events"] as? [[String: Any]]) ?? [] }
    let logged = events.map { "\($0["type"] as? String ?? ""): \($0["detail"] as? String ?? "")" }
    #expect(logged.contains("stop-note: Code: Parser half done"))
  }

  @Test
  internal func idleRefusesAStopNote() async throws {
    let daemon = try Harness()
    #expect(await daemon.app(.setStopNote("Parser half done")) == .failure(.notWorking))
  }

  @Test
  internal func theNextSessionsStatusShowsTheStopNote() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(.quiet)
    let sections: [PlannedSection] = [.init(label: "Draft", minutes: 10), .init(label: "Edit", minutes: 10)]
    _ = await daemon.cli(.plan(Plan(task: "Spec", sections: sections)))
    _ = await daemon.app(.setStopNote("Parser half done"))
    _ = await daemon.cli(.done)
    daemon.fakeClock.advance(by: .seconds(10 * 60))
    _ = await daemon.app(.setIntention("Edit"))
    #expect(await daemon.status()?.stopNote == "Parser half done")
  }

  @Test
  internal func theNoteShowsThroughTheNextSessionOnly() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(.quiet)
    let sections: [PlannedSection] = [
      .init(label: "Draft", minutes: 10), .init(label: "Edit", minutes: 10), .init(label: "Ship", minutes: 10),
    ]
    _ = await daemon.cli(.plan(Plan(task: "Spec", sections: sections)))
    _ = await daemon.app(.setStopNote(" Parser half done "))
    #expect(await daemon.status()?.stopNote == nil)
    _ = await daemon.cli(.done)
    #expect(await daemon.status()?.stopNote == nil)
    daemon.fakeClock.advance(by: .seconds(10 * 60))
    _ = await daemon.app(.setIntention("Edit"))
    #expect(await daemon.status()?.stopNote == "Parser half done")
    _ = await daemon.cli(.done)
    #expect(await daemon.status()?.stopNote == nil)
    daemon.fakeClock.advance(by: .seconds(10 * 60))
    _ = await daemon.app(.setIntention("Ship"))
    #expect(await daemon.status()?.stopNote == nil)
  }

  @Test
  internal func aNoteAfterThePlansLastSessionShowsInTheNextStart() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(.quiet)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    _ = await daemon.app(.setStopNote("Parser half done"))
    _ = await daemon.cli(.done)
    daemon.fakeClock.advance(by: .seconds(10 * 60))
    _ = await daemon.app(.setIntention("Edit"))
    _ = await daemon.cli(.start(minutes: 10, label: "Edit"))
    #expect(await daemon.status()?.stopNote == "Parser half done")
  }

  @Test
  internal func aBlankNoteKeepsTheLastOne() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(.quiet)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    _ = await daemon.app(.setStopNote("Parser half done"))
    #expect(await daemon.app(.setStopNote("  ")) == .ok)
    _ = await daemon.cli(.done)
    daemon.fakeClock.advance(by: .seconds(10 * 60))
    _ = await daemon.app(.setIntention("Edit"))
    _ = await daemon.cli(.start(minutes: 10, label: "Edit"))
    #expect(await daemon.status()?.stopNote == "Parser half done")
  }
}
