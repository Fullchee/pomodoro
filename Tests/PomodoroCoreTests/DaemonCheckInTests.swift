import Foundation
import Testing

@testable import PomodoroCore

private let kCheckInPath = "/api/check-ins/mac"

@Suite
internal struct DaemonCheckInTests {
  @Test
  internal func dueOnTheBreakLockOnly() async throws {
    let daemon = try await syncing()
    _ = await daemon.poll(.quiet)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    #expect(await daemon.status()?.checkInDue == false)
    daemon.fakeClock.advance(by: .seconds(600))
    #expect(await daemon.poll(.quiet)?.checkInDue == true)
  }

  @Test
  internal func refusedWhileWorking() async throws {
    let daemon = try await syncing()
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    #expect(await daemon.app(.checkIn(score: 5)) == .failure(.checkInNotDue))
    #expect(await daemon.app(.skipCheckIn) == .failure(.checkInNotDue))
  }

  @Test
  internal func notDueWithoutTheJournal() async throws {
    let daemon = try Harness()
    await onBreak(daemon)
    #expect(await daemon.status()?.checkInDue == false)
    #expect(await daemon.app(.checkIn(score: 5)) == .failure(.checkInNotDue))
  }

  @Test
  internal func anAnswerPostsWithTheSectionLabel() async throws {
    let daemon = try await syncing()
    await onBreak(daemon, label: "Review")
    guard case .status(let status) = await daemon.app(.checkIn(score: 3)) else {
      Issue.record("expected a status")
      return
    }
    #expect(status.checkInDue == false)
    await daemon.service.deliver()
    let body = try #require(try bodies(daemon.http, kCheckInPath).first)
    #expect(body["score"] as? Int == 3)
    #expect(body["doing"] as? String == "Review")
    #expect(await daemon.app(.checkIn(score: 3)) == .failure(.checkInNotDue))
  }

  @Test
  internal func skippingHidesItWithoutPosting() async throws {
    let daemon = try await syncing()
    await onBreak(daemon)
    guard case .status(let status) = await daemon.app(.skipCheckIn) else {
      Issue.record("expected a status")
      return
    }
    #expect(status.checkInDue == false)
    #expect(await daemon.app(.skipCheckIn) == .failure(.checkInNotDue))
    await daemon.service.deliver()
    #expect(daemon.http.requests(to: kCheckInPath).isEmpty)
  }

  @Test(arguments: [0, 9])
  internal func refusesABadScore(score: Int) async throws {
    let daemon = try await syncing()
    await onBreak(daemon)
    #expect(await daemon.app(.checkIn(score: score)) == .failure(.invalidScore(score)))
  }

  @Test
  internal func stormCapsPlansAndAutoStart() async throws {
    let daemon = try await syncing()
    await onBreak(daemon)
    _ = await daemon.app(.checkIn(score: 1))
    _ = await daemon.app(.setIntention("Next"))
    daemon.fakeClock.advance(by: .seconds(5 * 60))
    _ = await daemon.poll(.quiet)
    #expect(await daemon.status()?.phase == .idle)
    let long = Plan(
      task: "T",
      sections: [PlannedSection(label: "A", minutes: 25), PlannedSection(label: "B", minutes: 40)]
    )
    #expect(
      await daemon.cli(.plan(long)) == .failure(.invalidPlan(.overStormOrRainCap(index: 1, minutes: 40, cap: 25))))
    // Fixed rules and "not idle" still come first.
    #expect(
      await daemon.cli(.start(minutes: 60, label: "Code"))
        == .failure(.invalidPlan(.sectionTooLong(index: 0, minutes: 60))))
    _ = await daemon.cli(.changeSetting(name: "stormOrRainCapMinutes", value: 15, password: "holder"))
    await daemon.service.deliver()
    _ = await daemon.poll(Activity(idleSeconds: 0, call: .noCall))
    daemon.service.tick()
    #expect(await daemon.status()?.section?.minutes == 15)
    // A takeover of the auto-start is held to the cap too.
    #expect(
      await daemon.cli(.start(minutes: 20, label: "Code"))
        == .failure(.invalidPlan(.overStormOrRainCap(index: 0, minutes: 20, cap: 15))))
  }

  @Test
  internal func sunDoesNotCap() async throws {
    let daemon = try await syncing()
    await onBreak(daemon)
    _ = await daemon.app(.checkIn(score: 8))
    _ = await daemon.app(.setIntention("Next"))
    daemon.fakeClock.advance(by: .seconds(5 * 60))
    _ = await daemon.poll(.quiet)
    guard case .status(let status) = await daemon.cli(.start(minutes: 40, label: "Code")) else {
      Issue.record("expected the start to pass")
      return
    }
    #expect(status.section?.minutes == 40)
  }
}
