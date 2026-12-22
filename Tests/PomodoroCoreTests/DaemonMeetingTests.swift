import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct DaemonMeetingTests {
  private func withPatterns(_ patterns: [String] = ["sprint planning"]) async throws -> Harness {
    let daemon = try Harness()
    _ = await daemon.cli(.setPassword(current: nil, new: "holder"))
    _ = await daemon.cli(.setMeetingPatterns(patterns, password: "holder"))
    return daemon
  }

  /// A 10-minute section that has just run out.
  private func runOut(_ daemon: Harness) async {
    _ = await daemon.poll(.quiet)
    _ = await daemon.cli(.start(minutes: 10, label: "Notes"))
    daemon.fakeClock.advance(by: .seconds(600))
  }

  /// The app's poll with one event on now, from 5 minutes ago to 20 minutes from now.
  private func inEvent(
    _ daemon: Harness, title: String, call: CallReading = .noCall, isDeclined: Bool = false, showsAsFree: Bool = false
  ) -> Activity {
    let now = daemon.host.wallClock
    let event = CalendarEvent(
      title: title,
      start: now.addingTimeInterval(-5 * 60),
      end: now.addingTimeInterval(20 * 60),
      isAllDay: false,
      showsAsFree: showsAsFree,
      isDeclined: isDeclined,
      isCanceled: false,
      account: kWorkAccount,
    )
    let busy = BusyTimes(day: JournalDay.of(now), events: [event])
    return Activity(idleSeconds: Activity.quiet.idleSeconds, call: call, busy: busy)
  }

  @Test
  internal func aTitleContainingAPatternHoldsTheBreak() async throws {
    let daemon = try await withPatterns()
    await runOut(daemon)
    let status = await daemon.poll(inEvent(daemon, title: "Q4 Sprint Planning"))
    #expect(status?.phase == .meetingHold)
    #expect(status?.meetingHoldToday == .used)
  }

  @Test
  internal func theBreakStartsWhenTheMeetingEnds() async throws {
    let daemon = try await withPatterns()
    await runOut(daemon)
    _ = await daemon.poll(inEvent(daemon, title: "Sprint planning"))
    daemon.fakeClock.advance(by: .seconds(60))
    let after = await daemon.poll(.quiet)
    #expect(after?.phase == .onBreak)
    #expect(after?.remainingSeconds == 300)
  }

  @Test(arguments: [
    ("Standup", false, false), ("Sprint planning", true, false), ("Sprint planning", false, true),
  ])
  internal func otherEventsGetANormalBreak(title: String, isDeclined: Bool, showsAsFree: Bool) async throws {
    let daemon = try await withPatterns()
    await runOut(daemon)
    let event = inEvent(daemon, title: title, isDeclined: isDeclined, showsAsFree: showsAsFree)
    #expect(await daemon.poll(event)?.phase == .onBreak)
  }

  @Test
  internal func anEmptyListTurnsTheMeetingHoldOff() async throws {
    let daemon = try await withPatterns()
    #expect(await daemon.cli(.setMeetingPatterns([], password: "holder")) == .settings(Rules(), meetingPatterns: []))
    await runOut(daemon)
    let status = await daemon.poll(inEvent(daemon, title: "Sprint planning"))
    #expect(status?.phase == .onBreak)
    #expect(status?.meetingHoldToday == .off)
  }

  @Test
  internal func patternsAreTrimmedAndShownInTheSettings() async throws {
    let daemon = try await withPatterns(["  Sprint planning ", "1:1"])
    #expect(await daemon.cli(.settings) == .settings(Rules(), meetingPatterns: ["Sprint planning", "1:1"]))
    #expect(daemon.saved.config.meetingPatterns == ["Sprint planning", "1:1"])
    #expect(daemon.log.all.contains(.meetingPatternsSet(["Sprint planning", "1:1"])))
  }

  @Test
  internal func anEmptyPatternIsRefused() async throws {
    let daemon = try await withPatterns()
    #expect(
      await daemon.cli(.setMeetingPatterns(["Sprint", " "], password: "holder")) == .failure(.emptyMeetingPattern))
    #expect(await daemon.cli(.settings) == .settings(Rules(), meetingPatterns: ["sprint planning"]))
  }

  @Test
  internal func changingPatternsNeedsThePassword() async throws {
    let daemon = try await withPatterns()
    for _ in 1...3 {
      #expect(await daemon.cli(.setMeetingPatterns([""], password: "guess")) == .failure(.wrongPassword))
    }
    #expect(daemon.log.tampers == [.wrongPassword(times: 3)])
    #expect(await daemon.cli(.settings) == .settings(Rules(), meetingPatterns: ["sprint planning"]))
  }

  @Test
  internal func theUsedMeetingHoldSurvivesARestart() async throws {
    let first = try await withPatterns()
    await runOut(first)
    _ = await first.poll(inEvent(first, title: "Sprint planning"))
    let second = try Harness(directory: first.directory, clock: first.fakeClock)
    #expect(await second.poll(.quiet)?.meetingHoldToday == .used)
  }

  @Test
  internal func aMeetingOutlastingACallSavesTheUsedHold() async throws {
    let first = try await withPatterns()
    await runOut(first)
    _ = await first.poll(inEvent(first, title: "Sprint planning", call: .zoom))
    #expect(await first.status()?.meetingHoldToday == .unused)
    _ = await first.poll(inEvent(first, title: "Sprint planning"))
    let second = try Harness(directory: first.directory, clock: first.fakeClock)
    #expect(await second.poll(.quiet)?.meetingHoldToday == .used)
  }

  @Test
  internal func aRebootKeepsTheUsedMeetingHold() async throws {
    let first = try await withPatterns()
    await runOut(first)
    _ = await first.poll(inEvent(first, title: "Sprint planning"))
    let second = try Harness(directory: first.directory, bootSession: "boot-2")
    #expect(await second.poll(.quiet)?.meetingHoldToday == .used)
  }

  @Test
  internal func startingASectionKeepsTheUsedMeetingHold() async throws {
    let daemon = try await withPatterns()
    await runOut(daemon)
    _ = await daemon.poll(inEvent(daemon, title: "Sprint planning"))
    _ = await daemon.cli(.done)
    _ = await daemon.app(.setIntention("Next"))
    daemon.fakeClock.advance(by: .seconds(300))
    _ = await daemon.poll(.quiet)
    #expect(await daemon.cli(.start(minutes: 10, label: "Notes")) != .failure(.notIdle))
    daemon.fakeClock.advance(by: .seconds(600))
    #expect(await daemon.poll(inEvent(daemon, title: "Sprint planning"))?.phase == .onBreak)
  }

  @Test
  internal func withoutTheLockAppThereIsNoMeetingHold() async throws {
    let daemon = try await withPatterns()
    _ = await daemon.poll(inEvent(daemon, title: "Sprint planning"))
    _ = await daemon.cli(.start(minutes: 10, label: "Notes"))
    daemon.fakeClock.advance(by: .seconds(600))
    #expect(await daemon.status()?.phase == .onBreak)
  }

  @Test
  internal func theJournalAndActivityLogRecordTheMeetingHold() async throws {
    let daemon = try await syncing()
    _ = await daemon.cli(.setMeetingPatterns(["Sprint planning"], password: "holder"))
    await runOut(daemon)
    _ = await daemon.poll(inEvent(daemon, title: "Sprint planning"))
    _ = await daemon.poll(.quiet)
    let types = daemon.saved.journal.events.map(\.type)
    #expect(types.starts(with: ["meeting-hold", "meeting-hold-ended"]))
    #expect(
      daemon.log.all.contains { if case .timeline(.callHoldStarted(_, .meeting, nil, _)) = $0 { true } else { false } })
  }

  @Test
  internal func aCallInAHeldMeetingLogsTheMicApps() async throws {
    let daemon = try await syncing()
    _ = await daemon.cli(.setMeetingPatterns(["Sprint planning"], password: "holder"))
    await runOut(daemon)
    #expect(await daemon.poll(inEvent(daemon, title: "Sprint planning", call: .zoom))?.phase == .meetingHold)
    #expect(
      daemon.log.all.contains { entry in
        if case .timeline(.callHoldStarted(_, .meeting, let call, _)) = entry { call == .zoom } else { false }
      })
    let hold = daemon.saved.journal.events.first { $0.type == "meeting-hold" }
    #expect(hold?.detail.contains("Mic apps: us.zoom.xos") == true)
  }

  @Test
  internal func contextShowsThePatternsAndTheMeetingHold() async throws {
    let daemon = try await withPatterns()
    guard case .context(let context) = await daemon.cli(.context) else {
      Issue.record("expected a context")
      return
    }
    #expect(context.meetingPatterns == ["sprint planning"])
    #expect(context.status.meetingHoldToday == .unused)
  }
}
