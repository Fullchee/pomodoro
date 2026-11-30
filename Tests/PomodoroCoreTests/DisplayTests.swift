import PomodoroCore
import Testing

struct DisplayTests {
  @Test(arguments: [
    (Duration.seconds(1500), "25:00"), (.milliseconds(59_001), "1:00"), (.seconds(9), "0:09"), (.zero, "0:00"),
    (.seconds(-3), "0:00"),
  ])
  func clockRoundsUpToWholeSeconds(duration: Duration, text: String) {
    #expect(Display.clock(duration) == text)
  }

  @Test(arguments: [
    (Phase.idle, nil, "Pomodoro"), (.working, Duration.seconds(600), "10:00"), (.warning, .seconds(60), "1:00"),
    (.onBreak, .seconds(299), "Break 4:59"),
  ])
  func menuTitleShowsTimeLeft(phase: Phase, remaining: Duration?, title: String) {
    #expect(Display.menuTitle(phase: phase, remaining: remaining) == title)
  }

  @Test func lockShowsMissedSections() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(minutes: 10, label: "Email"), at: MonotonicInstant(nanoseconds: 0))
    _ = timeline.advance(to: MonotonicInstant(nanoseconds: 600_000_000_000))
    guard case .onBreak(let rest) = timeline.state else { Issue.record("expected a break"); return }
    #expect(Display.lockLines(for: rest, remaining: .seconds(300)) == ["Break", "5:00", "Email", "Section ran out of time"])
  }

  @Test func lockOmitsTheMissedLineForADoneSection() throws {
    var timeline = Timeline()
    _ = try timeline.start(.single(minutes: 10, label: "Email"), at: MonotonicInstant(nanoseconds: 0))
    _ = try timeline.finishSection(at: MonotonicInstant(nanoseconds: 0))
    guard case .onBreak(let rest) = timeline.state else { Issue.record("expected a break"); return }
    #expect(Display.lockLines(for: rest, remaining: .seconds(300)) == ["Break", "5:00", "Email"])
  }

  @Test(arguments: [
    (WarningLevel.none, nil), (.notice, "Break in 5:00. Wrap up."), (.urgent, "Break in 5:00. Save your work now."),
    (.countdown, "Locking in 5:00"),
  ])
  func warningTextPerLevel(level: WarningLevel, text: String?) {
    #expect(Display.warningText(level, remaining: .seconds(300)) == text)
  }
}
