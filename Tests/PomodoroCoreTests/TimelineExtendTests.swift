import Foundation
import PomodoroCore
import Testing

private let kNanosecondsPerMinute = 60_000_000_000.0

private let kDraftMinutes = 20

private let kEditMinutes = 25

private let kTwoSections = Plan(
  task: "Spec",
  sections: [
    PlannedSection(label: "Draft", minutes: kDraftMinutes), PlannedSection(label: "Edit", minutes: kEditMinutes),
  ]
)

private func instant(minutes: Double) -> MonotonicInstant {
  MonotonicInstant(nanoseconds: Int64(minutes * kNanosecondsPerMinute))
}

internal struct TimelineExtendTests {
  @Test
  internal func extendingASectionAddsThirtyMinutesAndALongBreak() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: instant(minutes: 0))
    let events = try timeline.extend(at: instant(minutes: 5))
    #expect(events == [.sectionExtended(label: "Draft", minutes: 50, at: instant(minutes: 5))])
    #expect(timeline.remaining(at: instant(minutes: 5)) == .seconds(45 * 60))
    #expect(timeline.advance(to: instant(minutes: 49)).isEmpty)
    let ended = timeline.advance(to: instant(minutes: 50))
    #expect(ended.last == .breakStarted(length: .seconds(10 * 60), at: instant(minutes: 50)))
  }

  @Test
  internal func extendingEndsTheAutoStartTakeoverWindow() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(), at: instant(minutes: 0), autoStarted: true)
    _ = try timeline.extend(at: instant(minutes: 1))
    #expect(!timeline.canStartPlan(at: instant(minutes: 2)))
  }

  @Test
  internal func extendingACallHoldCountsFromNow() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: instant(minutes: 0))
    _ = timeline.advance(to: instant(minutes: 20), inCall: true)
    let events = try timeline.extend(at: instant(minutes: 25))
    #expect(
      events == [
        .callHoldEnded(capReached: false, at: instant(minutes: 25)),
        .sectionExtended(label: "Draft", minutes: 50, at: instant(minutes: 25)),
      ])
    #expect(timeline.phase(at: instant(minutes: 25)) == .working)
    #expect(timeline.remaining(at: instant(minutes: 25)) == .seconds(30 * 60))
  }

  @Test
  internal func extendingABreakRunsTheSectionThirtyMoreMinutesThenMovesOn() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: instant(minutes: 0))
    _ = timeline.advance(to: instant(minutes: 20))
    let events = try timeline.extend(at: instant(minutes: 21))
    #expect(
      events == [
        .breakEnded(at: instant(minutes: 21)),
        .sectionStarted(label: "Draft", minutes: 30, at: instant(minutes: 21)),
      ])
    _ = timeline.advance(to: instant(minutes: 51))
    _ = try timeline.setIntention("Edit", at: instant(minutes: 52))
    let next = timeline.advance(to: instant(minutes: 56))
    #expect(next.last == .sectionStarted(label: "Edit", minutes: 25, at: instant(minutes: 56)))
  }

  @Test
  internal func extendingABreakCarriesItsTamperPenaltyToTheNextBreak() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(minutes: 20), at: instant(minutes: 0))
    timeline.addTamperPenalty()
    _ = timeline.advance(to: instant(minutes: 20))
    _ = try timeline.extend(at: instant(minutes: 21))
    #expect(timeline.penaltyMinutes == 5)
    let ended = timeline.advance(to: instant(minutes: 51))
    #expect(ended.last == .breakStarted(length: .seconds(10 * 60), at: instant(minutes: 51)))
  }

  @Test
  internal func extendingWhenIdleIsRefused() {
    var timeline = Timeline()
    #expect(throws: TimelineError.notWorking) { try timeline.extend(at: instant(minutes: 0)) }
  }
}
