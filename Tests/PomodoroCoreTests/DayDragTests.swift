import Foundation
import Testing

@testable import PomodoroCore

/// Now is 1:00 PM in Toronto; at 60 points an hour, one minute is one point and 9:00 AM sits at 540.
@Suite
internal struct DayDragTests {
  private static let code = DaySection(
    clientID: "code",
    task: "Ship",
    label: "Code",
    plannedMinutes: 25,
    startedAt: minutes(360),
    endedAt: minutes(390),
    outcome: .done
  )

  private static func layout(upcoming: DayLayout.Upcoming? = nil) -> DayLayout {
    DayLayout(sections: [code], upcoming: upcoming, now: minutes(600), pointsPerHour: 60)
  }

  private static func drag(at top: Double, upcoming: DayLayout.Upcoming? = nil) -> DayDrag {
    DayDrag(at: top, on: layout(upcoming: upcoming), sections: [code])
  }

  private static func times(_ section: DaySection) -> [String] {
    [Agenda.clock(section.startedAt), Agenda.clock(section.endedAt)]
  }

  @Test
  internal func aClickOnEmptyTimeMakesA25MinuteSectionAtTheNearest5Minutes() {
    let drag = Self.drag(at: 482)
    #expect(drag.grip == .create)
    #expect(Self.times(drag.clicked) == ["8:00 AM", "8:25 AM"])
    #expect(drag.clicked.plannedMinutes == 25)
  }

  @Test
  internal func aClickJustBeforeNowStopsAtNow() {
    #expect(Self.times(Self.drag(at: 770).clicked) == ["12:50 PM", "1:00 PM"])
  }

  @Test
  internal func draggingOverEmptyTimeSpansTheDragEitherWay() {
    let drag = Self.drag(at: 660)
    #expect(Self.times(drag.section(at: 600, on: Self.layout())) == ["10:00 AM", "11:00 AM"])
    #expect(drag.section(at: 600, on: Self.layout()).plannedMinutes == 60)
    #expect(Self.times(drag.section(at: 900, on: Self.layout())) == ["11:00 AM", "1:00 PM"])
  }

  @Test
  internal func draggingABlocksMiddleMovesItAndStopsAtNow() {
    let drag = Self.drag(at: 555)
    #expect(drag.grip == .move)
    let moved = drag.section(at: 615, on: Self.layout())
    #expect(Self.times(moved) == ["10:00 AM", "10:30 AM"])
    #expect(moved.clientID == "code" && moved.plannedMinutes == 25)
    #expect(Self.times(drag.section(at: 2_000, on: Self.layout())) == ["12:30 PM", "1:00 PM"])
  }

  @Test
  internal func draggingAnEdgeChangesOneEndAndKeeps5Minutes() {
    let start = Self.drag(at: 542)
    #expect(start.grip == .start)
    #expect(Self.times(start.section(at: 520, on: Self.layout())) == ["8:40 AM", "9:30 AM"])
    #expect(Self.times(start.section(at: 700, on: Self.layout())) == ["9:25 AM", "9:30 AM"])
    let end = Self.drag(at: 568)
    #expect(end.grip == .end)
    #expect(Self.times(end.section(at: 640, on: Self.layout())) == ["9:00 AM", "10:40 AM"])
  }

  @Test
  internal func theUpcomingBlockCantBeGrabbed() {
    let upcoming = DayLayout.Upcoming(label: "Next", task: "Ship", start: minutes(600), minutes: 25)
    #expect(Self.drag(at: 790, upcoming: upcoming).grip == .create)
  }
}
