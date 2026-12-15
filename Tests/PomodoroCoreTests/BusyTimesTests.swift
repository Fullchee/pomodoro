import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct BusyTimesTests {
  private let busy = BusyTimes(
    day: "2027-01-15",
    events: [workEvent("Sprint planning", from: -120, to: -60), workEvent("Standup", from: 60, to: 90)]
  )

  @Test
  internal func keepsOnlyWorkEvents() {
    var personal = workEvent("Meeting", from: 60, to: 90)
    personal.account = "me@gmail.com"
    let times = BusyTimes(day: "2027-01-15", events: [workEvent("Meeting", from: 60, to: 90), personal])
    #expect(times.intervals(at: kMorning) == [BusyInterval(start: minutes(60), end: minutes(90))])
  }

  @Test
  internal func noEventNowRunsTheBase() {
    #expect(busy.autoStartMinutes(at: kMorning, base: 25, gapMinutes: 5) == 25)
  }

  @Test
  internal func anEventNowBlocksAutoStart() {
    #expect(busy.autoStartMinutes(at: minutes(70), base: 25, gapMinutes: 5) == nil)
  }

  @Test
  internal func clipsToEndBeforeTheNextEvent() {
    #expect(busy.autoStartMinutes(at: minutes(40), base: 25, gapMinutes: 5) == 15)
  }

  @Test
  internal func tooCloseToAnEventForTheShortestSection() {
    #expect(busy.autoStartMinutes(at: minutes(46), base: 25, gapMinutes: 5) == nil)
  }

  @Test
  internal func anotherDaysTimesMeanNoEvent() {
    let stale = BusyTimes(day: "2027-01-14", events: [workEvent("Meeting", from: -1, to: 60)])
    #expect(stale.autoStartMinutes(at: kMorning, base: 20, gapMinutes: 5) == 20)
  }

  @Test
  internal func nextStartSkipsPastAndRunningEvents() {
    #expect(busy.nextStart(after: minutes(-90)) == minutes(60))
  }

  @Test
  internal func anotherDaysTimesHaveNoNextStart() {
    let stale = BusyTimes(day: "2027-01-14", events: [workEvent("Meeting", from: 10, to: 60)])
    #expect(stale.nextStart(after: kMorning) == nil)
  }

  @Test
  internal func anotherDaysTimesHaveNoIntervals() {
    let stale = BusyTimes(day: "2027-01-14", events: [workEvent("Meeting", from: 10, to: 60)])
    #expect(stale.intervals(at: kMorning).isEmpty)
  }

  @Test
  internal func anotherDaysReadHasAnUnknownSource() {
    let stale = BusyTimes(day: "2027-01-14", events: [workEvent("Meeting", from: 10, to: 60)])
    #expect(stale.source(at: kMorning) == .unknown)
  }

  @Test
  internal func todaysReadKeepsItsSource() {
    let denied = BusyTimes(day: "2027-01-15", source: .notAllowed)
    #expect(busy.source(at: kMorning) == .ok)
    #expect(denied.source(at: kMorning) == .notAllowed)
  }

  @Test(arguments: [(-90.0, true), (-60.0, false), (70.0, false), (-150.0, false)])
  internal func aHeldMeetingIsOnWithATitleContainingAPattern(at minute: Double, held: Bool) {
    #expect(busy.hasHeldMeeting(at: minutes(minute), patterns: ["SPRINT"]) == held)
  }

  @Test
  internal func anotherDaysEventHoldsNoMeeting() {
    let stale = BusyTimes(day: "2027-01-14", events: [workEvent("Sprint planning", from: -5, to: 20)])
    #expect(!stale.hasHeldMeeting(at: kMorning, patterns: ["Sprint planning"]))
  }

  @Test
  internal func anOldAppsUntitledBusyTimesDecodeWithItsTitledEvents() throws {
    let start = minutes(-5).timeIntervalSinceReferenceDate
    let end = minutes(20).timeIntervalSinceReferenceDate
    let call = #"{"micInUse":false,"cameraInUse":false,"micApps":[]}"#
    let untitled = #"{"day":"2027-01-15","source":"ok","busy":[{"start":1,"end":2}]}"#
    let titled = #"[{"title":"Sprint planning","start":\#(start),"end":\#(end)}]"#
    let old = #"{"idleSeconds":0,"call":\#(call),"busy":\#(untitled),"busyEvents":\#(titled)}"#
    let activity = try JSONDecoder().decode(Activity.self, from: Data(old.utf8))
    #expect(activity.busy.hasHeldMeeting(at: kMorning, patterns: ["sprint"]))
    #expect(activity.busy.intervals(at: kMorning) == [BusyInterval(start: minutes(-5), end: minutes(20))])
  }

  @Test
  internal func anOldDaemonReadsTheBusyStretches() throws {
    struct OldBusyTimes: Decodable {
      var day: String
      var busy: [BusyInterval]
    }
    let old = try JSONDecoder().decode(OldBusyTimes.self, from: JSONEncoder().encode(busy))
    #expect(old.busy == busy.intervals(at: kMorning))
  }
}
