import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct PlanContextTests {
  @Test
  internal func onlyTodaysBusyTimesCount() {
    let status = Status(Timeline(), at: MonotonicInstant(nanoseconds: 0))
    let stale = BusyTimes(day: "2027-01-14", source: .ok, busy: [BusyInterval(start: kMorning, end: minutes(30))])
    let context = PlanContext(
      now: kMorning,
      busy: stale,
      zone: .storm,
      rules: Rules(),
      meetingPatterns: [],
      status: status,
      history: []
    )
    #expect(context.calendar == .unknown)
    #expect(context.busy.isEmpty)
    #expect(context.day == "2027-01-15")
    #expect(context.maxSectionMinutes == 25)
    #expect(context.minSectionMinutes == 10)
  }

  @Test
  internal func historyShowsPlannedAndActual() {
    let finished = FinishedSection(
      clientID: UUID(),
      planID: UUID(),
      task: "T",
      label: "L",
      plannedMinutes: 25,
      startedAt: kMorning,
      endedAt: minutes(18.4),
      outcome: .done
    )
    let context = PlanContext(
      now: kMorning,
      busy: BusyTimes(day: "2027-01-15", source: .ok),
      zone: nil,
      rules: Rules(),
      meetingPatterns: [],
      status: Status(Timeline(), at: MonotonicInstant(nanoseconds: 0)),
      history: [finished]
    )
    #expect(context.calendar == .ok)
    #expect(context.maxSectionMinutes == 45)
    #expect(context.history.first?.actualMinutes == 18)
    #expect(context.history.first?.plannedMinutes == 25)
  }

  @Test
  internal func historyLeavesOutSectionsOverThirtyDaysOld() {
    let old = FinishedSection(
      clientID: UUID(),
      planID: UUID(),
      task: "T",
      label: "Old",
      plannedMinutes: 25,
      startedAt: minutes(-31 * 24 * 60),
      endedAt: minutes(-31 * 24 * 60 + 25),
      outcome: .done
    )
    let context = PlanContext(
      now: kMorning,
      busy: BusyTimes(day: "2027-01-15", source: .ok),
      zone: nil,
      rules: Rules(),
      meetingPatterns: [],
      status: Status(Timeline(), at: MonotonicInstant(nanoseconds: 0)),
      history: [old]
    )
    #expect(context.history.isEmpty)
  }
}
