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
  internal func extendingASectionAddsThirtyMinutesAndEarnsTheLongBreak() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: at(0))
    let events = try timeline.extend(at: at(5))
    let length = SectionLength(minutes: 50, breakMinutes: 15)
    #expect(
      events == [
        .extended(label: "Draft", at: at(5)),
        .sectionExtended(label: "Draft", length: length, at: at(5)),
      ])
    #expect(timeline.remaining(at: at(5)) == .seconds(45 * 60))
    #expect(timeline.catchUp(MacReading(now: at(49))).isEmpty)
    let ended = timeline.catchUp(MacReading(now: at(50)))
    #expect(ended.last == .breakStarted(length: .seconds(Rules.longBreakMinutes * 60), at: at(50)))
  }

  @Test
  internal func theBreakAfterAnExtensionReportsTheExtendedLength() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: at(0))
    _ = try timeline.extend(at: at(5))
    _ = timeline.catchUp(MacReading(now: at(50)))
    #expect(Status(timeline, at: at(51)).section?.minutes == 50)
  }

  @Test
  internal func extendingEndsTheAutoStartTakeoverWindow() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(label: "Draft"), at: at(0), autoStarted: true)
    _ = try timeline.extend(at: at(1))
    #expect(!timeline.canStartPlan(at: at(2)))
  }

  @Test
  internal func extendingACallHoldCountsFromNow() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: at(0))
    _ = timeline.catchUp(MacReading(now: at(20), inCall: true))
    let events = try timeline.extend(at: at(25))
    #expect(
      events == [
        .extended(label: "Draft", at: at(25)),
        .callHoldEnded(reason: .call, capReached: false, at: at(25)),
        .sectionExtended(label: "Draft", length: SectionLength(minutes: 55, breakMinutes: 15), at: at(25)),
      ])
    #expect(timeline.phase(at: at(25)) == .working)
    #expect(timeline.remaining(at: at(25)) == .seconds(30 * 60))
  }

  @Test
  internal func extendingABreakRunsTheSectionThirtyMoreMinutesThenMovesOn() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: at(0))
    _ = timeline.catchUp(MacReading(now: at(20)))
    let events = try timeline.extend(at: at(21))
    #expect(
      events == [
        .extended(label: "Draft", at: at(21)),
        .breakEnded(at: at(21)),
        .sectionStarted(label: "Draft", length: SectionLength(minutes: 30, breakMinutes: 15), at: at(21)),
      ])
    _ = timeline.catchUp(MacReading(now: at(51)))
    _ = try timeline.setIntention("Edit", at: at(52))
    let next = timeline.catchUp(MacReading(now: at(66)))
    let length = SectionLength(minutes: 25, breakMinutes: 5)
    #expect(next.last == .sectionStarted(label: "Edit", length: length, at: at(66)))
  }

  @Test
  internal func extendingABreakKeepsItsIntentionForTheNextBreak() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: at(0))
    _ = timeline.catchUp(MacReading(now: at(20)))
    _ = try timeline.setIntention("Polish intro", at: at(21))
    _ = try timeline.extend(at: at(22))
    _ = timeline.catchUp(MacReading(now: at(52)))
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
