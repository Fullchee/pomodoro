import Testing

@testable import PomodoroCore

private let kStart = MenuItem("Start…", .start)
private let kSetNextIntention = MenuItem("Set intention for the next session…", .setIntention(seed: ""))
private let kChangeIntention = MenuItem("Change intention…", .setIntention(seed: "Draft"))
private let kDone = MenuItem("Done, start break now", .done)
private let kExtend = MenuItem("Add 30 min (2 left today)", .extend)

/// The menu's phase items `elapsed` after the daemon answered with `status`.
private func menuItems(_ status: Status, elapsed: Duration = .zero) -> [MenuItem] {
  var daemonView = DaemonView()
  daemonView.apply(.status(status), at: at(0))
  return daemonView.screen(at: at(0) + elapsed, extensionPending: false).menuItems
}

internal struct AppScreenMenuTests {
  @Test
  internal func idleOffersAStartAndTheNextIntention() {
    #expect(DaemonView().screen(at: at(0), extensionPending: false).menuItems == [kStart, kSetNextIntention])
    #expect(menuItems(Status(Timeline(), at: at(0))) == [kStart, kSetNextIntention])
  }

  @Test(arguments: [(minute: 5.0, line: "Draft: 14:30 left"), (minute: 17.0, line: "Draft: 2:30 left")])
  internal func aWorkSessionShowsItsCountdownAndActions(minute: Double, line: String) throws {
    var status = try draftPlanStatus(at: minute)
    status.canExtend = true
    status.extensionsLeft = 2
    #expect(menuItems(status, elapsed: .seconds(30)) == [MenuItem(line), kChangeIntention, kDone, kExtend])
  }

  @Test
  internal func anAutoStartedWorkSessionStillOffersAStart() throws {
    var status = try draftPlanStatus(at: 5)
    status.canStartPlan = true
    #expect(menuItems(status) == [kStart, MenuItem("Draft: 15:00 left"), kChangeIntention, kDone])
  }

  @Test(arguments: [
    (phase: Phase.callHold, line: "In a call: the break starts when it ends, or in 15:00"),
    (phase: Phase.meetingHold, line: "In a Held meeting: the break starts when it ends, or in 15:00"),
  ])
  internal func aHeldBreakSaysWhatHoldsIt(phase: Phase, line: String) throws {
    var held = try draftPlanStatus(at: 5)
    held.phase = phase
    #expect(menuItems(held) == [MenuItem(line), kChangeIntention, kDone])
  }

  @Test(arguments: [Phase.working, .warning, .callHold, .meetingHold])
  internal func theStopNoteComesAfterTheCountdown(phase: Phase) throws {
    var status = try draftPlanStatus(at: 5)
    status.phase = phase
    status.stopNote = "Parser half done"
    #expect(menuItems(status).dropFirst().first == MenuItem("Where I stopped: Parser half done"))
  }

  @Test
  internal func aWorkSessionOutOfTimeOffersWhatIdleDoes() throws {
    var status = try draftPlanStatus(at: 5)
    status.canExtend = true
    #expect(menuItems(status, elapsed: .seconds(1_200)) == [kStart, kSetNextIntention])
  }

  @Test
  internal func anUnreadCalendarComesFirst() {
    var idle = Status(Timeline(), at: at(0))
    idle.calendar = .unknown
    #expect(menuItems(idle) == [MenuItem("Calendar: not read yet"), kStart, kSetNextIntention])
  }
}
