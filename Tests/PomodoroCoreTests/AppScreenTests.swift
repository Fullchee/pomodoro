import Foundation
import Testing

@testable import PomodoroCore

/// The screen `elapsed` after the daemon answered with `status`.
private func screen(_ status: Status, elapsed: Duration = .zero) -> AppScreen {
  var daemonView = DaemonView()
  daemonView.apply(.status(status), at: at(0))
  return daemonView.screen(at: at(0) + elapsed, extensionPending: false)
}

internal struct AppScreenTests {
  @Test
  internal func noStatusShowsOnlyTheGlyph() {
    let shown = DaemonView().screen(at: at(0), extensionPending: false)
    #expect(shown.content == .clear)
    #expect(shown.menuTitle.isEmpty)
    #expect(shown.glyph == .open)
    #expect(shown.badge == nil)
    #expect(!shown.enforcesBreak)
  }

  @Test
  internal func workingShowsTheMinutesAndTheBadge() throws {
    let shown = screen(try draftPlanStatus(at: 5))
    #expect(shown.content == .clear)
    #expect(shown.menuTitle == "15m")
    #expect(shown.glyph == .open)
    #expect(shown.badge?.label == "Draft")
    #expect(shown.badge?.text == "15m · Draft")
  }

  @Test
  internal func theWarningCarriesTheTimeLeftAndRules() throws {
    let working = try draftPlanStatus(at: 17)
    let shown = screen(working, elapsed: .seconds(30))
    #expect(shown.content == .warning(remaining: .seconds(150), rules: working.rules))
    #expect(shown.badge?.text == "3m · Draft")
  }

  @Test
  internal func theBreakLocksWithItsPrompts() throws {
    var onBreak = try draftPlanStatus(at: 21)
    onBreak.checkInDue = true
    onBreak.reviewDue = true
    let shown = screen(onBreak)
    #expect(
      shown.content
        == .lock(
          LockScreen(
            lines: ["Break: 5 min, after 20 min of work", "4m", "Draft"],
            phase: .review,
            breakLeft: .seconds(240),
            nextSection: LockScreen.NextSection(label: "Edit", task: "Spec", minutes: 40),
            checkInDue: true,
            review: "Draft",
            intentionDue: false,
            prefill: "Edit",
            extendsBreak: false,
            extendTitle: nil
          )
        )
    )
    #expect(shown.menuTitle == "Break 4m")
    #expect(shown.glyph == .locked)
    #expect(shown.badge == nil)
  }

  @Test
  internal func theBreakAfterAPlansLastSectionHasNoNextSection() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(label: "Draft", minutes: 20), at: at(0))
    _ = timeline.catchUp(MacReading(now: at(21)))
    let lock = try #require(screen(Status(timeline, at: at(21))).lock)
    #expect(lock.nextSection == nil)
    #expect(DayLayout.Upcoming(on: lock, at: minutes(0)) == nil)
  }

  @Test
  internal func theNextSectionStartsWhenTheCountedDownBreakEnds() throws {
    let lock = try #require(screen(try draftPlanStatus(at: 21), elapsed: .seconds(60)).lock)
    let expected = DayLayout.Upcoming(label: "Edit", task: "Spec", start: minutes(3), minutes: 40)
    #expect(DayLayout.Upcoming(on: lock, at: minutes(0)) == expected)
  }

  @Test
  internal func theBreaksLastMinuteOffersTheExtension() throws {
    var onBreak = try draftPlanStatus(at: 24)
    onBreak.canExtend = true
    onBreak.extensionsLeft = 2
    #expect(screen(onBreak).lock?.extendTitle == "Add 30 min (2 left today)")
  }

  @Test
  internal func aBreakPastItsTimeHoldsForTheIntention() throws {
    let shown = screen(try draftPlanStatus(at: 40))
    #expect(
      shown.lock?.lines == ["Break: 5 min, after 20 min of work", "0m", "Draft", "Your intention ends the break"]
    )
    #expect(shown.menuTitle == "Break 0m")
  }

  @Test
  internal func theCountdownBetweenPollsReachesTheHold() throws {
    let shown = screen(try draftPlanStatus(at: 21), elapsed: .seconds(300))
    #expect(
      shown.lock?.lines == ["Break: 5 min, after 20 min of work", "0m", "Draft", "Your intention ends the break"]
    )
  }

  @Test
  internal func aBreakAtZeroWithItsIntentionSetReadsAsIdle() throws {
    var onBreak = try draftPlanStatus(at: 40)
    onBreak.intentionDue = false
    let shown = screen(onBreak)
    #expect(shown.content == .clear)
    #expect(shown.menuTitle.isEmpty)
    #expect(shown.glyph == .open)
  }

  @Test
  internal func aWorkSessionAtZeroReadsAsIdle() throws {
    let shown = screen(try draftPlanStatus(at: 5), elapsed: .seconds(1_200))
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
            lines: ["Ready to work", "Your intention starts the session"],
            phase: nil,
            breakLeft: nil,
            nextSection: nil,
            checkInDue: false,
            review: nil,
            intentionDue: true,
            prefill: nil,
            extendsBreak: false,
            extendTitle: nil
          )
        )
    )
  }

  @Test
  internal func aHeldCallNamesItself() throws {
    var held = try draftPlanStatus(at: 5)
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
    _ = timeline.catchUp(MacReading(now: at(75)))
    let shown = screen(Status(timeline, at: at(76)))
    #expect(shown.lock?.lines.first == "Break: 15 min, after 75 min of work")
  }
}
