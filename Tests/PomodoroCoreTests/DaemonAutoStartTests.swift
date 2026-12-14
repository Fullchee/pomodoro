import Foundation
import Testing

@testable import PomodoroCore

internal struct DaemonAutoStartTests {
  @Test
  internal func withNoIntentionTheLockAsksForOneAndNothingStarts() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(Activity(idleSeconds: 2, call: .noCall))
    daemon.service.tick()
    let status = await daemon.status()
    #expect(status?.phase == .idle)
    #expect(status?.intentionDue == true)
  }

  @Test
  internal func quietMeansNoIntentionLock() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(.quiet)
    #expect(await daemon.status()?.intentionDue == false)
  }

  @Test
  internal func settingTheIntentionStartsTheDefaultSectionWithIt() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(Activity(idleSeconds: 2, call: .noCall))
    _ = await daemon.app(.setIntention("Write the spec"))
    daemon.service.tick()
    let status = await daemon.status()
    #expect(status?.phase == .working)
    #expect(status?.intentionDue == false)
    #expect(status?.section?.label == "Write the spec")
    #expect(status?.section?.minutes == Rules.defaultSectionMinutes)
    #expect(status?.section?.autoStarted == true)
    #expect(status?.canStartPlan == true)
  }

  @Test
  internal func quietOrGoneMeansNoAutoStart() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.setIntention("Code"))
    daemon.service.tick()
    _ = await daemon.poll(.quiet)
    daemon.service.tick()
    #expect(await daemon.status()?.phase == .idle)
    _ = await daemon.poll(Activity(idleSeconds: 0, call: .noCall))
    daemon.fakeClock.advance(by: .seconds(10))
    daemon.service.tick()
    #expect(await daemon.status()?.phase == .idle)
  }

  @Test
  internal func aPlanTakesOverInTheFirstMinutes() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.setIntention("Code"))
    _ = await daemon.poll(Activity(idleSeconds: 0, call: .noCall))
    daemon.service.tick()
    daemon.fakeClock.advance(by: .seconds(120))
    guard case .status(let status) = await daemon.cli(.start(minutes: 30, label: "Real")) else {
      Issue.record("expected the plan to start")
      return
    }
    #expect(status.section?.label == "Real")
    #expect(status.remainingSeconds == 28 * 60)
    #expect(status.canStartPlan == false)
  }

  @Test
  internal func afterTheWindowAPlanWaits() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.setIntention("Code"))
    _ = await daemon.poll(Activity(idleSeconds: 0, call: .noCall))
    daemon.service.tick()
    daemon.fakeClock.advance(by: .seconds(5 * 60))
    #expect(await daemon.cli(.start(minutes: 30, label: "Late")) == .failure(.notIdle))
  }
}
