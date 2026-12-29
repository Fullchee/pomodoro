import Foundation
import Testing

@testable import PomodoroCore

private let kSecondsPerHour = 3_600.0

private let kHoldLine = "Your intention ends the break"

/// A Friday from 10:00 AM in Toronto, so Extensions are allowed.
@MainActor
@Suite
internal final class DaemonLinkTests {
  private static let plan = Plan(
    task: "Ship",
    sections: [PlannedSection(label: "Draft", minutes: 20), PlannedSection(label: "Edit", minutes: 25)]
  )

  private let daemon: Harness
  private let transport: HeldTransport
  private let link: DaemonLink
  private var logged: [String] = []
  /// What the app was told, in order: "changed" or the refusal to show.
  private var heard: [String] = []

  private var refusals: [String] { heard.filter { $0 != "changed" } }

  private var offersExtension: Bool { link.screen.menuItems.contains { $0.action == .extend } }

  internal init() throws {
    daemon = try Harness()
    daemon.host.moveWallClock(by: 7 * kSecondsPerHour)
    transport = HeldTransport(InProcessTransport(service: daemon.service, connection: Harness.appConnection))
    link = DaemonLink(daemon: DaemonClient(transport: transport), clock: daemon.fakeClock)
    link.onLog = { [weak self] in self?.logged.append($0) }
    link.onChange = { [weak self] in self?.heard.append("changed") }
    link.onRefusal = { [weak self] in self?.heard.append($0.description) }
  }

  /// "Draft" is running, with "Edit" after its Break.
  private func startWork() async {
    await link.poll(.quiet)?.value
    await link.send(.plan(Self.plan))?.value
    heard = []
  }

  /// The five-minute Break after "Draft".
  private func startBreak() async {
    await startWork()
    daemon.fakeClock.advance(by: .seconds(20 * 60))
    await link.poll(.quiet)?.value
    heard = []
  }

  @Test
  internal func oneUnansweredPollAtATime() async {
    transport.holdNext()
    let first = link.poll(.quiet)
    await transport.held()
    #expect(link.poll(.quiet) == nil)
    transport.release()
    await first?.value
    #expect(link.poll(.quiet) != nil)
  }

  @Test
  internal func anUnreachableDaemonKeepsTheBreakLockedUntilItsOwnEnd() async {
    await startBreak()
    transport.setConnected(false)
    await link.poll(.quiet)?.value
    daemon.fakeClock.advance(by: .seconds(4 * 60))
    #expect(link.screen.lock?.lines == ["Break: 5 min, after 20 min of work", "1m", "Draft"])
    #expect(link.screen.enforcesBreak)
    daemon.fakeClock.advance(by: .seconds(60))
    #expect(link.screen.content == .clear)
    #expect(!link.screen.enforcesBreak)
    #expect(link.screen.menuItems.compactMap(\.action) == [.start, .setIntention(seed: "")])
  }

  @Test
  internal func pressingRestCalmsTheLockAtOnceAndLastsThroughPolls() async {
    await startBreak()
    #expect(link.screen.lock?.phase == .review)
    link.startRest()
    #expect(heard == ["changed"])
    #expect(link.screen.lock?.phase == .rest)
    await link.poll(.quiet)?.value
    #expect(link.screen.lock?.phase == .rest)
  }

  @Test
  internal func pressingRestOutsideABreakSavesNothingForTheNextOne() async {
    await startWork()
    link.startRest()
    daemon.fakeClock.advance(by: .seconds(20 * 60))
    await link.poll(.quiet)?.value
    #expect(link.screen.lock?.phase == .review)
  }

  @Test
  internal func anUnreachableDaemonLiftsTheStartLock() async {
    await link.poll(Activity(idleSeconds: 2, call: .noCall))?.value
    #expect(link.screen.lock?.breakLeft == nil && link.screen.lock?.intentionDue == true)
    transport.setConnected(false)
    await link.send(.setIntention("Draft"))?.value
    #expect(link.screen.content == .clear)
    #expect(refusals.isEmpty)
  }

  @Test
  internal func aRefusalStillHoldsTheBreakForItsIntentionUntilTheNextStatus() async {
    await startBreak()
    await link.send(.setIntention(""))?.value
    #expect(link.error == .emptyIntention)
    daemon.fakeClock.advance(by: .seconds(5 * 60))
    #expect(link.screen.lock?.lines.last == kHoldLine)
    #expect(link.screen.enforcesBreak)
    await link.poll(.quiet)?.value
    #expect(link.error == nil)
  }

  @Test
  internal func anAnswerWithoutAStatusKeepsTheErrorAndTheCountdown() async {
    await startWork()
    transport.setConnected(false)
    await link.poll(.quiet)?.value
    transport.setConnected(true)
    daemon.fakeClock.advance(by: .seconds(5 * 60))
    await link.send(.today)?.value
    #expect(link.error != nil)
    #expect(link.screen.menuTitle == "15m")
  }

  @Test
  internal func oneUnansweredExtensionAtATimeEvenAcrossAPoll() async {
    await startWork()
    #expect(offersExtension)
    transport.holdNext()
    let first = link.send(.extend)
    #expect(heard == ["changed"])
    await transport.held()
    #expect(!offersExtension)
    await link.poll(.quiet)?.value
    #expect(!offersExtension)
    #expect(link.send(.extend) == nil)
    transport.release()
    await first?.value
    #expect(offersExtension)
    #expect(link.screen.menuTitle == "50m")
    #expect(link.send(.extend) != nil)
  }

  @Test
  internal func oneUnansweredDoneAtATime() async {
    await startWork()
    transport.holdNext()
    let first = link.send(.done)
    await transport.held()
    #expect(link.send(.done) == nil)
    transport.release()
    await first?.value
    #expect(link.screen.enforcesBreak)
    #expect(refusals.isEmpty)
    #expect(link.send(.done) != nil)
  }

  @Test
  internal func aRefusalIsShownAfterTheScreenChanges() async {
    await startWork()
    await link.send(.setIntention(""))?.value
    #expect(heard == ["changed", DaemonError.emptyIntention.description])
    #expect(logged.isEmpty)
  }

  @Test
  internal func aRefusalOnTheBreakIsOnlyLogged() async {
    await startBreak()
    await link.send(.checkIn(score: 3))?.value
    daemon.host.moveWallClock(by: -7 * kSecondsPerHour)
    await link.send(.extend)?.value
    #expect(refusals.isEmpty)
    #expect(logged.count == 2)
  }

  @Test
  internal func aRefusalThatArrivesUnderANewBreakIsOnlyLogged() async {
    await startWork()
    _ = await daemon.cli(.done)
    transport.holdNext()
    let sending = link.send(.done)
    await transport.held()
    await link.poll(.quiet)?.value
    #expect(link.screen.enforcesBreak)
    transport.release()
    await sending?.value
    #expect(refusals.isEmpty)
    #expect(logged.count == 1)
  }

  @Test
  internal func aLockAnswerRefusedAfterTheLockLiftedIsOnlyLogged() async {
    await startBreak()
    transport.holdNext()
    let answering = link.send(.checkIn(score: 3))
    await transport.held()
    _ = await daemon.cli(.extend)
    await link.poll(.quiet)?.value
    #expect(link.screen.lock == nil)
    transport.release()
    await answering?.value
    #expect(refusals.isEmpty)
    #expect(logged.count == 1)
  }

  @Test
  internal func anExtensionRefusedAfterTheLockLiftedIsShown() async {
    await startBreak()
    daemon.host.moveWallClock(by: -7 * kSecondsPerHour)
    transport.holdNext()
    let extending = link.send(.extend)
    await transport.held()
    daemon.host.moveWallClock(by: 7 * kSecondsPerHour)
    _ = await daemon.cli(.extend)
    await link.poll(.quiet)?.value
    transport.release()
    await extending?.value
    #expect(refusals.count == 1)
    #expect(logged.isEmpty)
  }

  @Test
  internal func reportsAndNotesThatFailAreOnlyLogged() async {
    await startWork()
    transport.setConnected(false)
    await link.send(.report(.lockEscaped(reason: "Spaces")))?.value
    await link.send(.standupNote("Shipped it"))?.value
    await link.send(.setStopNote("Parser half done"))?.value
    #expect(heard.isEmpty)
    #expect(link.error == nil)
    let problems = logged.map { $0.prefix { $0 != ":" } }
    #expect(problems == ["report not delivered", "stand-up note not sent", "stop note not saved"])
  }

  deinit {
    // Each test's daemon is in memory.
  }
}
