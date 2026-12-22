import Foundation
import PomodoroCore
import Synchronization
import Testing

private let kProtocolMinutes = 20

private let kDaemonMinutes = 35

private let kCLIMinutes = 15

private let kThreeSections = Plan(
  task: "Write M2",
  sections: [
    PlannedSection(label: "Protocol", minutes: kProtocolMinutes),
    PlannedSection(label: "Daemon", minutes: kDaemonMinutes),
    PlannedSection(label: "CLI", minutes: kCLIMinutes),
  ]
)

internal struct DaemonServiceTests {
  @Test
  internal func startsIdle() async throws {
    let daemon = try Harness()
    #expect(await daemon.status()?.phase == .idle)
  }

  @Test
  internal func startRunsOneSection() async throws {
    let daemon = try Harness()
    guard case .status(let status) = await daemon.cli(.start(minutes: 20, label: "Email")) else {
      Issue.record("expected a status")
      return
    }
    #expect(status.phase == .working)
    #expect(status.section?.label == "Email")
    #expect(status.remainingSeconds == 1_200)
    let length = SectionLength(minutes: 20, breakMinutes: 5)
    let started = TimelineEvent.sectionStarted(label: "Email", length: length, at: daemon.fakeClock.now)
    #expect(daemon.log.all.contains(.timeline(started)))
  }

  @Test
  internal func startWhileWorkingIsRefused() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.start(minutes: 20, label: "Code"))
    #expect(await daemon.cli(.start(minutes: 20, label: "Code")) == .failure(.notIdle))
  }

  @Test
  internal func planBreakingARuleIsRejectedWithTheRule() async throws {
    let daemon = try Harness()
    let plan = Plan(
      task: "Big",
      sections: [PlannedSection(label: "A", minutes: 20), PlannedSection(label: "B", minutes: 60)]
    )
    let response = await daemon.cli(.plan(plan))
    #expect(response == .failure(.invalidPlan(.sectionTooLong(index: 1, minutes: 60))))
    #expect(await daemon.status()?.phase == .idle)
  }

  @Test
  internal func threeSectionPlanRunsToTheEnd() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.attachApp(.quiet))
    _ = await daemon.cli(.plan(kThreeSections))
    let clock = daemon.fakeClock
    clock.advance(by: .seconds(20 * 60))
    #expect(await daemon.status()?.phase == .onBreak)
    _ = await daemon.app(.setIntention("Daemon"))
    clock.advance(by: .seconds(5 * 60))
    #expect(await daemon.status()?.section?.label == "Daemon")
    _ = await daemon.cli(.done)
    let afterDone = await daemon.status()
    #expect(afterDone?.section?.outcome == .done)
    #expect(afterDone?.section?.breakMinutes == 5)
    _ = await daemon.app(.setIntention("CLI"))
    clock.advance(by: .seconds(5 * 60))
    #expect(await daemon.status()?.section?.label == "CLI")
    clock.advance(by: .seconds(15 * 60))
    _ = await daemon.app(.setIntention("Rest"))
    clock.advance(by: .seconds(5 * 60))
    #expect(await daemon.status()?.phase == .idle)
    #expect(daemon.log.tampers.isEmpty)
  }

  @Test
  internal func doneWithNoSectionIsRefused() async throws {
    let daemon = try Harness()
    #expect(await daemon.cli(.done) == .failure(.notWorking))
  }

  @Test
  internal func ticksPassDeadlinesWithNoRequests() throws {
    let daemon = try Harness()
    _ = daemon.service.handle(.start(minutes: 10, label: "Code"), from: Harness.appConnection)
    daemon.fakeClock.advance(by: .seconds(600))
    daemon.service.tick()
    #expect(daemon.log.all.contains(.timeline(.breakStarted(length: .seconds(300), at: daemon.fakeClock.now))))
  }

  @Test
  internal func sleepAsLongAsTheBreakRestsTheSection() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.start(minutes: 25, label: "Read"))
    daemon.fakeClock.advance(by: .seconds(60))
    daemon.fakeClock.sleep(for: .seconds(6 * 60))
    #expect(await daemon.status()?.phase == .idle)
    #expect(daemon.log.all.contains { if case .timeline(.sectionEnded(_, .rested, _)) = $0 { true } else { false } })
  }

  @Test
  internal func shortSleepKeepsTheSectionRunning() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.start(minutes: 25, label: "Read"))
    daemon.fakeClock.sleep(for: .seconds(60))
    let status = await daemon.status()
    #expect(status?.phase == .working)
    #expect(status?.remainingSeconds == 24 * 60)
  }

  @Test
  internal func sleepDuringABreakCountsAsBreak() async throws {
    let daemon = try Harness()
    _ = await daemon.app(.attachApp(.quiet))
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    _ = await daemon.cli(.done)
    _ = await daemon.app(.setIntention("Next"))
    daemon.fakeClock.sleep(for: .seconds(5 * 60))
    #expect(await daemon.status()?.phase == .idle)
  }
}
