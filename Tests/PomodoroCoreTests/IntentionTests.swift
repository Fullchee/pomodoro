import Foundation
import Testing

@testable import PomodoroCore

private let kDraftMinutes = 20

private let kEditMinutes = 40

private let kTwoSections = Plan(
  task: "Spec",
  sections: [
    PlannedSection(label: "Draft", minutes: kDraftMinutes), PlannedSection(label: "Edit", minutes: kEditMinutes),
  ]
)

/// The two-section plan, on the break after "Draft".
private func onBreak() throws -> Timeline {
  var timeline = Timeline()
  _ = try timeline.start(kTwoSections, at: at(0))
  _ = timeline.catchUp(MacReading(now: at(Double(kDraftMinutes))))
  return timeline
}

internal struct IntentionTests {
  @Test
  internal func theBreakHoldsPastItsTimeUntilAnIntention() throws {
    var timeline = try onBreak()
    #expect(timeline.catchUp(MacReading(now: at(40))).isEmpty)
    #expect(timeline.phase(at: at(40)) == .onBreak)
    #expect(timeline.remaining(at: at(40)) == .zero)
    #expect(Status(timeline, at: at(40)).intentionDue)
    #expect(Status(timeline, at: at(40)).holdsForIntention(remaining: .zero))
    #expect(!Status(timeline, at: at(21)).holdsForIntention(remaining: .minutes(4)))
  }

  @Test
  internal func anIntentionAfterTheBreakStartsTheNextSectionNow() throws {
    var timeline = try onBreak()
    _ = timeline.catchUp(MacReading(now: at(40)))
    let events = try timeline.setIntention("  Tighten the intro ", at: at(40))
    #expect(
      events == [
        .intentionSet("Tighten the intro", at: at(40)),
        .breakEnded(at: at(40)),
        .sectionStarted(label: "Tighten the intro", length: SectionLength(minutes: 40, breakMinutes: 10), at: at(40)),
      ])
    #expect(timeline.remaining(at: at(40)) == .minutes(40))
  }

  @Test
  internal func anIntentionDuringTheBreakWaitsForItsEnd() throws {
    var timeline = try onBreak()
    #expect(try timeline.setIntention("Tighten", at: at(21)) == [.intentionSet("Tighten", at: at(21))])
    #expect(timeline.phase(at: at(22)) == .onBreak)
    #expect(!Status(timeline, at: at(22)).intentionDue)
    #expect(!Status(timeline, at: at(22)).holdsForIntention(remaining: .zero))
    let events = timeline.catchUp(MacReading(now: at(25)))
    let length = SectionLength(minutes: 40, breakMinutes: 10)
    #expect(events.last == .sectionStarted(label: "Tighten", length: length, at: at(25)))
  }

  @Test
  internal func anEmptyIntentionIsRefused() throws {
    var timeline = try onBreak()
    #expect(throws: TimelineError.emptyIntention) { try timeline.setIntention(" \n", at: at(21)) }
  }

  @Test
  internal func theStatusOffersThePlannedLabel() throws {
    let timeline = try onBreak()
    #expect(Status(timeline, at: at(21)).nextLabel == "Edit")
  }

  @Test
  internal func afterThePlansLastSectionTheIntentionLabelsTheNextStart() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(label: "Code", minutes: 10), at: at(0))
    _ = timeline.catchUp(MacReading(now: at(10)))
    #expect(Status(timeline, at: at(10)).nextLabel == nil)
    _ = try timeline.setIntention("Inbox zero", at: at(15))
    #expect(timeline.state == .idle)
    #expect(timeline.pendingIntention == "Inbox zero")
    _ = try timeline.start(.single(label: "Inbox zero"), at: at(30), autoStarted: true)
    #expect(timeline.pendingIntention == nil)
  }

  @Test
  internal func anAgentsPlanKeepsItsLabelsAndDropsThePendingIntention() throws {
    var timeline = Timeline()
    _ = try timeline.setIntention("Inbox zero", at: at(0))
    _ = try timeline.start(kTwoSections, at: at(1))
    #expect(Status(timeline, at: at(1)).section?.label == "Draft")
    #expect(timeline.pendingIntention == nil)
  }

  @Test
  internal func aLabelledManualStartKeepsItsLabel() throws {
    var timeline = Timeline()
    _ = try timeline.setIntention("Inbox zero", at: at(0))
    _ = try timeline.start(.single(label: "Taxes"), at: at(0))
    #expect(Status(timeline, at: at(0)).section?.label == "Taxes")
  }

  @Test
  internal func workingRenamesTheRunningSection() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: at(0))
    let events = try timeline.setIntention("Outline", at: at(5))
    #expect(events == [.relabeled(from: "Draft", to: "Outline", at: at(5))])
    #expect(Status(timeline, at: at(5)).section?.label == "Outline")
    #expect(timeline.remaining(at: at(5)) == .minutes(15))
  }

  @Test
  internal func theSameLabelLogsNoRename() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: at(0))
    #expect(try timeline.setIntention("Draft", at: at(5)).isEmpty)
  }

  @Test
  internal func aCallHoldRenamesTheHeldSection() throws {
    var timeline = Timeline()
    _ = try timeline.start(kTwoSections, at: at(0))
    _ = timeline.catchUp(MacReading(now: at(20), inCall: true))
    _ = try timeline.setIntention("Outline", at: at(21))
    #expect(timeline.phase(at: at(21)) == .callHold)
    #expect(Status(timeline, at: at(21)).section?.label == "Outline")
  }

  @Test
  internal func theReviewIsAnsweredOncePerBreak() throws {
    var timeline = try onBreak()
    #expect(Status(timeline, at: at(21)).reviewDue)
    #expect(try timeline.review(.partly, at: at(21)) == [.reviewed(label: "Draft", review: .partly, at: at(21))])
    #expect(!Status(timeline, at: at(21)).reviewDue)
    #expect(throws: TimelineError.reviewNotDue) { try timeline.review(.yes, at: at(22)) }
  }

  @Test
  internal func extendingABreakAddsFiveMinutes() throws {
    var timeline = try onBreak()
    #expect(try timeline.extendBreak(at: at(21)) == [.breakExtended(minutes: 5, at: at(21))])
    #expect(timeline.remaining(at: at(21)) == .minutes(9))
  }

  @Test
  internal func aTimeUpBreakIsExtendedFromNow() throws {
    var timeline = try onBreak()
    _ = try timeline.extendBreak(at: at(40))
    #expect(timeline.remaining(at: at(40)) == .minutes(5))
  }

  @Test
  internal func onlyABreakCanBeExtended() throws {
    var timeline = Timeline()
    #expect(throws: TimelineError.notOnBreak) { try timeline.extendBreak(at: at(0)) }
    _ = try timeline.start(kTwoSections, at: at(0))
    #expect(throws: TimelineError.notOnBreak) { try timeline.extendBreak(at: at(1)) }
  }

  @Test
  internal func theReviewIsRefusedOffTheBreak() throws {
    var timeline = Timeline()
    #expect(throws: TimelineError.reviewNotDue) { try timeline.review(.yes, at: at(0)) }
    #expect(!Status(timeline, at: at(0)).reviewDue)
  }

  @Test
  internal func aSavedTimelineKeepsItsPendingIntention() throws {
    var timeline = Timeline()
    _ = try timeline.setIntention("Inbox zero", at: at(0))
    let decoded = try JSONDecoder().decode(Timeline.self, from: JSONEncoder().encode(timeline))
    #expect(decoded.pendingIntention == "Inbox zero")
  }

  @Test(arguments: [(SectionReview.yes, "Yes"), (.partly, "Partly"), (.no, "No")])
  internal func reviewButtonsAreTitled(review: SectionReview, title: String) {
    #expect(review.title == title)
  }
}
