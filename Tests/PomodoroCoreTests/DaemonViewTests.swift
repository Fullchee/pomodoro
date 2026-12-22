import PomodoroCore
import Testing

private let kUnreachable = DaemonResponse.failure(.unreachable("no reply"))

private let kOnBreakMinute = 21.0

private let kExtensionsLeft = 2

/// The Break after "Draft", four minutes before its end, with an Extension on offer.
private func breakStatus() throws -> Status {
  var onBreak = try draftPlanStatus(at: kOnBreakMinute)
  onBreak.canExtend = true
  onBreak.extensionsLeft = kExtensionsLeft
  return onBreak
}

/// What the app heard when the daemon answered at minute 0 with `status`.
private func heard(_ status: Status) -> DaemonView {
  var daemonView = DaemonView()
  daemonView.apply(.status(status), at: at(0))
  return daemonView
}

internal struct DaemonViewTests {
  @Test
  internal func anUnreachableDaemonKeepsTheBreakLockedUntilItsOwnEnd() throws {
    var daemonView = heard(try breakStatus())
    daemonView.apply(kUnreachable, at: at(1))
    #expect(daemonView.screen(at: at(3)).lock?.lines == ["Break: 5 min, after 20 min of work", "1m", "Draft"])
    let ended = daemonView.screen(at: at(4))
    #expect(ended.content == .clear)
    #expect(ended.menuTitle.isEmpty)
    #expect(ended.glyph == .open)
  }

  @Test
  internal func aRefusalStillHoldsTheBreakForItsIntention() throws {
    var daemonView = heard(try breakStatus())
    daemonView.apply(kUnreachable, at: at(1))
    daemonView.apply(.failure(.emptyIntention), at: at(2))
    #expect(daemonView.screen(at: at(5)).lock?.lines.last == "Set your intention to end the break")
    #expect(daemonView.error == .emptyIntention)
  }

  @Test
  internal func aNewStatusClearsTheErrorAndRestartsTheCountdown() throws {
    var daemonView = heard(try breakStatus())
    daemonView.apply(kUnreachable, at: at(1))
    daemonView.apply(.status(try draftPlanStatus(at: 40)), at: at(19))
    #expect(daemonView.error == nil)
    #expect(daemonView.screen(at: at(19)).lock?.lines.last == "Set your intention to end the break")
    daemonView.apply(.status(try draftPlanStatus(at: 5)), at: at(20))
    #expect(daemonView.remaining(at: at(22)) == .seconds(780))
  }

  @Test
  internal func anUnreachableDaemonLiftsTheStartLock() {
    var idle = Status(Timeline(), at: at(0))
    idle.intentionDue = true
    var daemonView = heard(idle)
    #expect(daemonView.screen(at: at(0)).lock != nil)
    daemonView.apply(kUnreachable, at: at(1))
    #expect(daemonView.screen(at: at(1)).content == .clear)
  }

  @Test(arguments: [DaemonResponse.ok, .today([])])
  internal func anAnswerWithoutAStatusChangesNothing(_ answer: DaemonResponse) throws {
    var daemonView = heard(try breakStatus())
    daemonView.apply(kUnreachable, at: at(1))
    daemonView.apply(answer, at: at(2))
    #expect(daemonView.error == .unreachable("no reply"))
    #expect(daemonView.remaining(at: at(3)) == .seconds(60))
  }

  @Test
  internal func aPendingExtensionBlocksAnotherUntilItIsAnswered() throws {
    let onBreak = try breakStatus()
    var daemonView = heard(onBreak)
    let first = daemonView.beginExtension()
    let second = daemonView.beginExtension()
    #expect(first)
    #expect(!second)
    // This poll was answered before the extension, so it still shows the old Break.
    daemonView.apply(.status(onBreak), at: at(1))
    #expect(daemonView.screen(at: at(1)).extendTitle == nil)
    #expect(daemonView.screen(at: at(1)).lock?.extendTitle == nil)
    let afterTheOldPoll = daemonView.beginExtension()
    #expect(!afterTheOldPoll)

    daemonView.endExtension(.failure(.noExtensionsLeft), at: at(2))
    #expect(daemonView.error == .noExtensionsLeft)
    #expect(daemonView.screen(at: at(2)).extendTitle == "Add 30 min (2 left today)")
    let afterTheAnswer = daemonView.beginExtension()
    #expect(afterTheAnswer)
  }
}
