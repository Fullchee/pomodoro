import Foundation
import PomodoroCore
import Testing

private let kDraftMinutes = 20

private let kEditMinutes = 25

private let kTwoSections = Plan(
  task: "Spec",
  sections: [
    PlannedSection(label: "Draft", minutes: kDraftMinutes), PlannedSection(label: "Edit", minutes: kEditMinutes),
  ]
)

internal struct TimelineExtendTests {
  @Test
  internal func extendingASectionAddsThirtyMinutesAndALongBreak() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: at(0))
    let events = try timeline.extend(at: at(5))
    #expect(events == [.sectionExtended(label: "Draft", minutes: 50, at: at(5))])
    #expect(timeline.remaining(at: at(5)) == .seconds(45 * 60))
    #expect(timeline.advance(to: at(49)).isEmpty)
    let ended = timeline.advance(to: at(50))
    #expect(ended.last == .breakStarted(length: .seconds(10 * 60), at: at(50)))
  }

  @Test
  internal func theBreakAfterAnExtensionReportsTheExtendedLength() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: at(0))
    _ = try timeline.extend(at: at(5))
    _ = timeline.advance(to: at(50))
    #expect(Status(timeline, at: at(51)).section?.minutes == 50)
  }

  @Test
  internal func extendingEndsTheAutoStartTakeoverWindow() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(), at: at(0), autoStarted: true)
    _ = try timeline.extend(at: at(1))
    #expect(!timeline.canStartPlan(at: at(2)))
  }

  @Test
  internal func extendingACallHoldCountsFromNow() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: at(0))
    _ = timeline.advance(to: at(20), inCall: true)
    let events = try timeline.extend(at: at(25))
    #expect(
      events == [
        .callHoldEnded(capReached: false, at: at(25)),
        .sectionExtended(label: "Draft", minutes: 55, at: at(25)),
      ])
    #expect(timeline.phase(at: at(25)) == .working)
    #expect(timeline.remaining(at: at(25)) == .seconds(30 * 60))
  }

  @Test
  internal func extendingABreakRunsTheSectionThirtyMoreMinutesThenMovesOn() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: at(0))
    _ = timeline.advance(to: at(20))
    let events = try timeline.extend(at: at(21))
    #expect(
      events == [
        .breakEnded(at: at(21)),
        .sectionStarted(label: "Draft", minutes: 30, at: at(21)),
      ])
    _ = timeline.advance(to: at(51))
    _ = try timeline.setIntention("Edit", at: at(52))
    let next = timeline.advance(to: at(56))
    #expect(next.last == .sectionStarted(label: "Edit", minutes: 25, at: at(56)))
  }

  @Test
  internal func extendingABreakCarriesItsTamperPenaltyToTheNextBreak() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(minutes: 20), at: at(0))
    timeline.addTamperPenalty()
    _ = timeline.advance(to: at(20))
    _ = try timeline.extend(at: at(21))
    #expect(timeline.penaltyMinutes == 5)
    let ended = timeline.advance(to: at(51))
    #expect(ended.last == .breakStarted(length: .seconds(10 * 60), at: at(51)))
  }

  @Test
  internal func extendingABreakPastItsTimeCarriesNoServedPenalty() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(minutes: 20), at: at(0))
    timeline.addTamperPenalty()
    _ = timeline.advance(to: at(20))
    _ = try timeline.extend(at: at(40))
    #expect(timeline.penaltyMinutes == 0)
  }

  @Test
  internal func extendingABreakKeepsItsIntentionForTheNextBreak() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: at(0))
    _ = timeline.advance(to: at(20))
    _ = try timeline.setIntention("Polish intro", at: at(21))
    _ = try timeline.extend(at: at(22))
    _ = timeline.advance(to: at(52))
    let status = Status(timeline, at: at(53))
    #expect(status.nextLabel == "Polish intro")
    #expect(status.intentionDue)
  }

  @Test
  internal func extendingWhenIdleIsRefused() {
    var timeline = Timeline()
    #expect(throws: TimelineError.notWorking) { try timeline.extend(at: at(0)) }
  }
}
