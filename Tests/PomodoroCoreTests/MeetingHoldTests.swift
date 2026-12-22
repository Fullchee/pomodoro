import Foundation
import PomodoroCore
import Testing

private let kToday = "2027-01-15"
private let kTomorrow = "2027-01-16"

internal struct MeetingHoldTests {
  /// A call cap above the Meeting hold's, so a test can tell the two apart.
  private func longCallCap() throws -> Timeline {
    var rules = Rules()
    rules.callDelayCapMinutes = 90
    var timeline = Timeline(rules: rules)
    _ = try timeline.start(.single(label: "Code", minutes: 20), at: at(0))
    return timeline
  }

  /// Holds for a meeting, then lets the meeting end and the break run out.
  private func usedTodaysHold() throws -> Timeline {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(20), heldMeetingDay: kToday))
    _ = timeline.catchUp(MacReading(now: at(30)))
    _ = try timeline.setIntention("Next", at: at(40))
    _ = try timeline.start(.single(label: "Write", minutes: 20), at: at(40))
    return timeline
  }

  @Test
  internal func sectionEndingInAHeldMeetingWaits() throws {
    var timeline = try working()
    let events = timeline.catchUp(MacReading(now: at(20), heldMeetingDay: kToday))
    #expect(events == [.callHoldStarted(label: "Code", reason: .meeting, call: nil, at: at(20))])
    #expect(timeline.phase(at: at(21)) == .meetingHold)
    #expect(timeline.remaining(at: at(21)) == .seconds(29 * 60))
    #expect(!timeline.meetingHoldUnused(on: kToday))
  }

  @Test
  internal func meetingEndingStartsAMissedBreakThen() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(20), heldMeetingDay: kToday))
    #expect(timeline.catchUp(MacReading(now: at(25), heldMeetingDay: kToday)).isEmpty)
    let events = timeline.catchUp(MacReading(now: at(32)))
    #expect(
      events == [
        .callHoldEnded(reason: .meeting, capReached: false, at: at(32)),
        .sectionEnded(label: "Code", outcome: .missed, breakMinutes: 10, at: at(32)),
        .breakStarted(length: .seconds(600), at: at(32)),
      ])
  }

  @Test
  internal func theCapLocksAtSixtyMinutesWhateverTheCallCap() throws {
    var timeline = try longCallCap()
    _ = timeline.catchUp(MacReading(now: at(20), heldMeetingDay: kToday))
    let events = timeline.catchUp(MacReading(now: at(83), heldMeetingDay: kToday))
    #expect(events.first == .callHoldEnded(reason: .meeting, capReached: true, at: at(80)))
    #expect(breakOf(timeline)?.startedAt == at(80))
  }

  @Test
  internal func theSecondHeldMeetingOfTheDayGetsANormalBreak() throws {
    var timeline = try usedTodaysHold()
    let events = timeline.catchUp(MacReading(now: at(60), heldMeetingDay: kToday))
    #expect(events.last == .breakStarted(length: .seconds(300), at: at(60)))
  }

  @Test
  internal func theNextDayHoldsAgain() throws {
    var timeline = try usedTodaysHold()
    #expect(timeline.meetingHoldUnused(on: kTomorrow))
    #expect(timeline.catchUp(MacReading(now: at(60), heldMeetingDay: kTomorrow)).count == 1)
    #expect(timeline.phase(at: at(60)) == .meetingHold)
  }

  @Test
  internal func aCallInAHeldMeetingSharesOneHold() throws {
    var timeline = try longCallCap()
    _ = timeline.catchUp(MacReading(now: at(20), call: .zoom, heldMeetingDay: kToday))
    #expect(timeline.phase(at: at(20)) == .meetingHold)
    let events = timeline.catchUp(MacReading(now: at(83), call: .zoom, heldMeetingDay: kToday))
    #expect(events.first == .callHoldEnded(reason: .meeting, capReached: true, at: at(80)))
  }

  @Test
  internal func aCallAloneLeavesTheMeetingHoldUnused() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(20), call: .zoom))
    _ = timeline.catchUp(MacReading(now: at(25)))
    #expect(timeline.meetingHoldUnused(on: kToday))
  }

  @Test
  internal func aMeetingOutlastingTheCallUsesTheMeetingHold() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(20), call: .zoom, heldMeetingDay: kToday))
    #expect(timeline.meetingHoldUnused(on: kToday))
    #expect(timeline.catchUp(MacReading(now: at(25), heldMeetingDay: kToday)).isEmpty)
    #expect(!timeline.meetingHoldUnused(on: kToday))
  }

  @Test
  internal func aMeetingStartingInACallHoldJoinsIt() throws {
    var timeline = try longCallCap()
    _ = timeline.catchUp(MacReading(now: at(20), call: .zoom))
    #expect(timeline.phase(at: at(20)) == .callHold)
    _ = timeline.catchUp(MacReading(now: at(25), call: .zoom, heldMeetingDay: kToday))
    #expect(timeline.phase(at: at(25)) == .meetingHold)
    #expect(timeline.remaining(at: at(25)) == .seconds(55 * 60))
  }

  @Test
  internal func aMeetingStartingPastTheMeetingCapLeavesTheCallHold() throws {
    var timeline = try longCallCap()
    _ = timeline.catchUp(MacReading(now: at(20), call: .zoom))
    #expect(timeline.catchUp(MacReading(now: at(85), call: .zoom, heldMeetingDay: kToday)).isEmpty)
    #expect(timeline.phase(at: at(85)) == .callHold)
    #expect(timeline.meetingHoldUnused(on: kToday))
  }

  @Test
  internal func doneInAMeetingHoldStartsTheBreakAsMissed() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(20), heldMeetingDay: kToday))
    let events = try timeline.finishSection(at: at(22))
    #expect(events.first == .callHoldEnded(reason: .meeting, capReached: false, at: at(22)))
    #expect(breakOf(timeline)?.outcome == .missed)
  }

  @Test
  internal func sleepEndsTheMeetingHoldAndCountsAsBreak() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(20), heldMeetingDay: kToday))
    _ = timeline.catchUp(MacReading(now: at(40), slept: .seconds(19 * 60)))
    _ = try timeline.setIntention("Next", at: at(40))
    #expect(timeline.state == .idle)
  }

  @Test
  internal func aSettingsChangeKeepsTheUsedHold() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(20), heldMeetingDay: kToday))
    _ = timeline.catchUp(MacReading(now: at(30)))
    _ = try timeline.setIntention("Next", at: at(40))
    var changed = Rules()
    changed.callDelayCapMinutes = 90
    _ = try timeline.start(.single(label: "Write", minutes: 20), at: at(40), rules: changed)
    #expect(timeline.rules == changed)
    #expect(!timeline.meetingHoldUnused(on: kToday))
  }

  @Test
  internal func aRebootKeepsOnlyTheUsedHold() throws {
    var timeline = try usedTodaysHold()
    _ = timeline.catchUp(MacReading(now: at(60)))
    _ = try timeline.setIntention("Next", at: at(70))
    var changed = Rules()
    changed.callDelayCapMinutes = 90
    let rebooted = timeline.afterReboot(rules: changed)
    #expect(rebooted.rules == changed)
    #expect(rebooted.state == .idle)
    #expect(rebooted.pendingIntention == nil)
    #expect(!rebooted.meetingHoldUnused(on: kToday))
    #expect(rebooted.meetingHoldUnused(on: kTomorrow))
  }

  @Test
  internal func aTimelineSavedBeforeMeetingHoldsStillLoads() throws {
    var timeline = try working()
    _ = timeline.catchUp(MacReading(now: at(20), call: .zoom))
    var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(timeline)) as? [String: Any])
    var state = try #require(json["state"] as? [String: Any])
    var hold = try #require(state["callHold"] as? [String: Any])
    hold["reason"] = nil
    state["callHold"] = hold
    json["state"] = state
    json["meetingHoldDay"] = nil
    let old = try JSONDecoder().decode(Timeline.self, from: JSONSerialization.data(withJSONObject: json))
    #expect(old == timeline)
  }
}
