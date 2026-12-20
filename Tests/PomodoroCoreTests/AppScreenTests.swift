import Foundation
import PomodoroCore
import Testing

private let kDraftMinutes = 20

private let kEditMinutes = 40

private let kPlan = Plan(
  task: "Spec",
  sections: [
    PlannedSection(label: "Draft", minutes: kDraftMinutes), PlannedSection(label: "Edit", minutes: kEditMinutes),
  ]
)

/// The two-section plan, read at `minutes` after it started: working until 20, then on the break after "Draft".
private func status(at minutes: Double) throws -> Status {
  var timeline = Timeline()
  _ = try timeline.start(kPlan, at: at(0))
  _ = timeline.advance(to: at(minutes))
  return Status(timeline, at: at(minutes))
}

private func screen(
  _ status: Status?,
  elapsed: Duration = .zero,
  daemonUnreachable: Bool = false,
  extendPending: Bool = false
) -> AppScreen {
  AppScreen(status: status, elapsed: elapsed, daemonUnreachable: daemonUnreachable, extendPending: extendPending)
}

internal struct AppScreenTests {
  @Test
  internal func noStatusShowsOnlyTheGlyph() {
    let shown = screen(nil)
    #expect(shown.content == .clear)
    #expect(shown.menuTitle.isEmpty)
    #expect(shown.glyph == .open)
    #expect(shown.badge == nil)
    #expect(shown.extendTitle == nil)
  }

  @Test
  internal func workingShowsTheMinutesAndTheBadge() throws {
    let shown = screen(try status(at: 5))
    #expect(shown.content == .clear)
    #expect(shown.menuTitle == "15m")
    #expect(shown.glyph == .open)
    #expect(shown.badge?.label == "Draft")
    #expect(shown.badge?.text == "15m · Draft")
  }

  @Test
  internal func theWarningCarriesTheTimeLeftAndRules() throws {
    let working = try status(at: 17)
    let shown = screen(working, elapsed: .seconds(30))
    #expect(shown.content == .warning(remaining: .seconds(150), rules: working.rules))
    #expect(shown.badge?.text == "3m · Draft")
  }

  @Test
  internal func theBreakLocksWithItsPrompts() throws {
    var onBreak = try status(at: 21)
    onBreak.checkInDue = true
    onBreak.reviewDue = true
    onBreak.nextLabel = "Edit"
    let shown = screen(onBreak)
    #expect(
      shown.content
        == .lock(
          LockScreen(
            lines: ["Break: 5 min, after 20 min of work", "4m", "Draft"],
            breakLeft: .seconds(240),
            checkInDue: true,
            review: "Draft",
            intentionDue: true,
            prefill: "Edit",
            extendsBreak: true,
            extendTitle: nil
          )
        )
    )
    #expect(shown.menuTitle == "Break 4m")
    #expect(shown.glyph == .locked)
    #expect(shown.badge == nil)
  }

  @Test
  internal func theBreakOffersTheExtensionUntilOneIsPending() throws {
    var onBreak = try status(at: 21)
    onBreak.canExtend = true
    onBreak.extensionsLeft = 2
    #expect(screen(onBreak).extendTitle == "Add 30 min (2 left today)")
    #expect(screen(onBreak).lock?.extendTitle == "Add 30 min (2 left today)")
    #expect(screen(onBreak, extendPending: true).extendTitle == nil)
    #expect(screen(onBreak, extendPending: true).lock?.extendTitle == nil)
  }

  @Test
  internal func aBreakPastItsTimeHoldsForTheIntention() throws {
    let shown = screen(try status(at: 40))
    #expect(
      shown.lock?.lines == ["Break: 5 min, after 20 min of work", "0m", "Draft", "Set your intention to end the break"]
    )
    #expect(shown.menuTitle == "Break 0m")
  }

  @Test
  internal func theCountdownBetweenPollsReachesTheHold() throws {
    let shown = screen(try status(at: 21), elapsed: .seconds(300))
    #expect(
      shown.lock?.lines == ["Break: 5 min, after 20 min of work", "0m", "Draft", "Set your intention to end the break"]
    )
  }

  @Test
  internal func anUnreachableDaemonLiftsTheHeldBreak() throws {
    let shown = screen(try status(at: 40), daemonUnreachable: true)
    #expect(shown.content == .clear)
    #expect(shown.menuTitle.isEmpty)
    #expect(shown.glyph == .open)
  }

  @Test
  internal func anUnreachableDaemonKeepsABreakWithTimeLeft() throws {
    let shown = screen(try status(at: 21), daemonUnreachable: true)
    #expect(shown.lock?.lines == ["Break: 5 min, after 20 min of work", "4m", "Draft"])
  }

  @Test
  internal func aBreakAtZeroWithItsIntentionSetReadsAsIdle() throws {
    var onBreak = try status(at: 40)
    onBreak.intentionDue = false
    let shown = screen(onBreak)
    #expect(shown.content == .clear)
    #expect(shown.menuTitle.isEmpty)
    #expect(shown.glyph == .open)
  }

  @Test
  internal func aWorkSessionAtZeroReadsAsIdle() throws {
    let shown = screen(try status(at: 5), elapsed: .seconds(1_200))
    #expect(shown.content == .clear)
    #expect(shown.badge == nil)
  }

  @Test
  internal func autoStartWaitingForAnIntentionShowsTheStartLock() {
    var idle = Status(Timeline(), at: at(0))
    idle.intentionDue = true
    #expect(
      screen(idle).content
        == .lock(
          LockScreen(
            lines: ["Ready to work", "Set your intention to start a session"],
            breakLeft: nil,
            checkInDue: false,
            review: nil,
            intentionDue: true,
            prefill: nil,
            extendsBreak: false,
            extendTitle: nil
          )
        )
    )
    #expect(screen(idle, daemonUnreachable: true).content == .clear)
  }

  @Test
  internal func aHeldCallNamesItself() throws {
    var held = try status(at: 5)
    held.phase = .callHold
    #expect(screen(held).menuTitle == "Call 15m")
    held.phase = .meetingHold
    #expect(screen(held).menuTitle == "Meeting 15m")
    #expect(screen(held).badge?.text == "15m · Draft")
  }

  @Test
  internal func theBreakLockSaysWhyItIsThatLong() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(label: "Draft", minutes: 45), at: at(0))
    _ = try timeline.extend(at: at(5))
    _ = timeline.advance(to: at(75))
    let shown = screen(Status(timeline, at: at(76)))
    #expect(shown.lock?.lines.first == "Break: 15 min, after 75 min of work")
  }
}
