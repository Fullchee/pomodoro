import Foundation
import Testing

@testable import PomodoroCore

/// Every report here arrives at `seconds(100)` on the monotonic clock and `kMorning` on the wall clock.
@Suite
internal struct LastActivityTests {
  private static let patterns = ["sprint planning"]

  private func reported(
    idleSeconds: Int = 0, call: CallReading = .noCall, events: [CalendarEvent] = []
  ) -> LastActivity {
    let busy = BusyTimes(day: JournalDay.of(kMorning), events: events)
    var last = LastActivity()
    last.take(Activity(idleSeconds: idleSeconds, call: call, busy: busy), at: seconds(100))
    return last
  }

  private func event(from start: Double, to end: Double) -> CalendarEvent {
    CalendarEvent(
      title: "Sprint planning",
      start: minutes(start),
      end: minutes(end),
      isAllDay: false,
      showsAsFree: false,
      isDeclined: false,
      isCanceled: false,
      account: kWorkAccount
    )
  }

  private func reading(_ last: LastActivity, at now: Int, slept: Duration = .zero) -> MacReading {
    let wall = kMorning.addingTimeInterval(Double(now - 100))
    return last.reading(at: Moment(now: seconds(now), wall: wall), slept: slept, meetingPatterns: Self.patterns)
  }

  private func autoStartMinutes(
    _ last: LastActivity, at now: Int = 100, rules: Rules = Rules(), zone: CheckInZone? = nil
  ) -> Int? {
    last.autoStartMinutes(at: Moment(now: seconds(now), wall: kMorning), rules: rules, zone: zone)
  }

  @Test
  internal func withNoReportOnlyTheSleepIsKnown() {
    let last = LastActivity()
    #expect(reading(last, at: 100, slept: .seconds(60)) == MacReading(now: seconds(100), slept: .seconds(60)))
    #expect(last.busy == .unread)
    #expect(autoStartMinutes(last) == nil)
  }

  @Test
  internal func aCallCountsForFiveSeconds() {
    let last = reported(call: .zoom)
    #expect(reading(last, at: 105).call == .zoom)
    #expect(reading(last, at: 106).call == nil)
  }

  @Test
  internal func dictationIsNotReadAsACall() {
    let hex = CallReading(micInUse: true, cameraInUse: false, micApps: ["com.kitlangton.Hex"])
    #expect(reading(reported(call: hex), at: 100).call == nil)
  }

  @Test
  internal func idleTimeIsMeasuredFromTheReportsArrival() {
    let last = reported(idleSeconds: 30)
    #expect(reading(last, at: 104).idleSince == seconds(70))
    #expect(reading(last, at: 106).idleSince == nil)
  }

  @Test
  internal func aHeldMeetingNeedsAFreshReport() {
    let last = reported(events: [event(from: -5, to: 20)])
    #expect(reading(last, at: 105).heldMeetingDay == "2027-01-15")
    #expect(reading(last, at: 106).heldMeetingDay == nil)
  }

  @Test
  internal func theCalendarOutlivesTheApp() {
    let last = reported(events: [event(from: 10, to: 20)])
    #expect(reading(last, at: 400).nextEventAt == seconds(700))
    #expect(last.busy.source(at: minutes(5)) == .ok)
  }

  @Test
  internal func autoStartNeedsAFreshReportWithRecentInput() {
    #expect(autoStartMinutes(reported(idleSeconds: 59), at: 105) == 25)
    #expect(autoStartMinutes(reported(idleSeconds: 60), at: 105) == nil)
    #expect(autoStartMinutes(reported(idleSeconds: 59), at: 106) == nil)
  }

  @Test(arguments: [(CheckInZone.storm, 15), (.rain, 15), (.cloud, 25), (.sun, 25)])
  internal func autoStartStaysUnderTheStormOrRainCap(zone: CheckInZone, minutes: Int) {
    var rules = Rules()
    rules.stormOrRainCapMinutes = 15
    #expect(autoStartMinutes(reported(), rules: rules, zone: zone) == minutes)
  }

  @Test
  internal func aCapAboveTheDefaultLengthDoesNotRaiseAutoStart() {
    var rules = Rules()
    rules.stormOrRainCapMinutes = 40
    #expect(autoStartMinutes(reported(), rules: rules, zone: .storm) == 25)
  }

  /// The default 5-minute calendar gap and the 5-minute break leave 10 minutes free before the event.
  @Test(arguments: [(35.0, 25), (34, 24), (20, 10), (19, nil), (-5, nil)] as [(Double, Int?)])
  internal func autoStartLeavesRoomBeforeTheNextEvent(eventStart: Double, minutes: Int?) {
    #expect(autoStartMinutes(reported(events: [event(from: eventStart, to: 60)])) == minutes)
  }

  @Test
  internal func aLongerCalendarGapShortensAutoStart() {
    var rules = Rules()
    rules.calendarGapMinutes = 10
    #expect(autoStartMinutes(reported(events: [event(from: 35, to: 60)]), rules: rules) == 20)
  }

  @Test(arguments: [(CheckInZone.storm, 15), (.rain, 15), (.cloud, 20), (.sun, 20)])
  internal func aStormOrRainBreakNeedsMoreRoomBeforeAnEvent(zone: CheckInZone, minutes: Int) {
    #expect(autoStartMinutes(reported(events: [event(from: 30, to: 60)]), zone: zone) == minutes)
  }

  @Test
  internal func theShorterOfTheCapAndTheRoomBeforeAnEventWins() {
    var rules = Rules()
    rules.stormOrRainCapMinutes = 15
    #expect(autoStartMinutes(reported(events: [event(from: 30, to: 60)]), rules: rules, zone: .rain) == 15)
    #expect(autoStartMinutes(reported(events: [event(from: 27, to: 60)]), rules: rules, zone: .rain) == 12)
  }

  @Test
  internal func aNewReportReplacesTheLast() {
    var last = reported(call: .zoom, events: [event(from: 10, to: 20)])
    last.take(.quiet, at: seconds(200))
    #expect(reading(last, at: 200) == MacReading(now: seconds(200), idleSince: seconds(80)))
  }
}
