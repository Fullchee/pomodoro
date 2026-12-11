import Foundation
import Testing

@testable import PomodoroCore

/// `minutes(600)` is 1:00 PM in Toronto; at 60 points an hour, one minute is one point.
@Suite
internal struct DayLayoutTests {
  private static let now = minutes(600)

  private static func section(
    _ label: String,
    from start: Double,
    to end: Double,
    _ outcome: SectionOutcome = .done
  ) -> DaySection {
    DaySection(
      clientID: label,
      task: "Ship",
      label: label,
      plannedMinutes: 25,
      startedAt: minutes(start),
      endedAt: minutes(end),
      outcome: outcome
    )
  }

  private static func layout(
    _ sections: [DaySection],
    upcoming: DayLayout.Upcoming? = nil,
    now: Date = now
  ) -> DayLayout {
    DayLayout(sections: sections, upcoming: upcoming, now: now, pointsPerHour: 60)
  }

  @Test
  internal func hoursRunFromMidnightToAnHourPastNow() {
    let layout = Self.layout([])
    #expect(layout.hours.first == DayLayout.Hour(top: 0, text: "12:00 AM"))
    #expect(layout.hours.map(\.text).last == "01:00 PM")
    #expect(layout.height == 840)
  }

  @Test
  internal func aTopMapsBackToItsTime() {
    let layout = Self.layout([])
    #expect(layout.top(of: minutes(540)) == 720)
    #expect(layout.date(atTop: 720) == minutes(540))
  }

  @Test
  internal func blocksSitAtTheirStartAndSpanTheirLength() {
    let layout = Self.layout([
      Self.section("Missed", from: 300, to: 325, .missed), Self.section("Code", from: 540, to: 580),
    ])
    let code = DayLayout.Block(
      clientID: "Code",
      kind: .done,
      top: 720,
      height: 40,
      start: "12:00 PM",
      label: "Code",
      task: "Ship",
      length: "40min"
    )
    #expect(layout.blocks.last == code)
    #expect(layout.blocks.first?.kind == .missed)
    #expect(layout.blocks.first?.top == 480)
  }

  @Test
  internal func aShortBlockStaysReadable() {
    let layout = Self.layout([Self.section("Quick", from: 540, to: 545)])
    #expect(layout.blocks.first?.height == DayLayout.minimumBlockHeight)
  }

  @Test
  internal func theNowLineRoundsDownToTheMinute() {
    let layout = Self.layout([], now: minutes(600.5))
    #expect(layout.nowTop == 780)
    #expect(layout.nowText == "1:00 PM")
    #expect(layout == Self.layout([], now: minutes(600.9)))
  }

  @Test
  internal func theUpcomingBlockComesLastAndCanStretchTheHours() {
    let upcoming = DayLayout.Upcoming(label: "Test", task: "Ship", start: minutes(630), minutes: 45)
    let layout = Self.layout([Self.section("Code", from: 540, to: 580)], upcoming: upcoming)
    let test = DayLayout.Block(
      clientID: nil,
      kind: .upcoming,
      top: 810,
      height: 45,
      start: "1:30 PM",
      label: "Test",
      task: "Ship",
      length: "45min"
    )
    #expect(layout.blocks.last == test)
    #expect(layout.hours.map(\.text).last == "02:00 PM")
    #expect(layout.height == 900)
  }

  @Test(arguments: [(100.0, 705.0), (1_000.0, 0.0)])
  internal func scrollsToShowTheHoursBeforeNow(visible: Double, top: Double) {
    // Hours midnight to 2 PM: 840 points, now at 780.
    #expect(Self.layout([]).scrollTop(visibleHeight: visible) == top)
  }

  @Test(arguments: [(-180.0, "12:00 AM"), (360.0, "09:00 AM"), (540.0, "12:00 PM"), (780.0, "04:00 PM")])
  internal func hourLabelsPadToTwoDigits(at minute: Double, text: String) {
    #expect(DayLayout.hourText(minutes(minute)) == text)
  }
}
