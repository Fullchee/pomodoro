import AppKit
import PomodoroCore
import Testing

@testable import Pomodoro

@MainActor
@Suite(.showsWindows)
internal struct WarningPanelTests {
  @Test(arguments: [200, 30])
  internal func theFiveAndOneMinuteWarningsShowTheStoppingPointButton(seconds: Int) {
    let panel = WarningPanel()
    panel.show(banner(secondsLeft: seconds))
    defer { panel.show(nil) }
    #expect(!panel.stoppingPointButton.isHidden)
    #expect(!panel.panel.ignoresMouseEvents)
  }

  @Test
  internal func theCountdownHidesTheButtonAndLetsClicksThrough() {
    let panel = WarningPanel()
    panel.show(banner(secondsLeft: 200))
    panel.show(banner(secondsLeft: 5))
    defer { panel.show(nil) }
    #expect(panel.stoppingPointButton.isHidden)
    #expect(panel.panel.ignoresMouseEvents)
  }

  @Test
  internal func noBannerTakesThePanelOffTheScreen() {
    let panel = WarningPanel()
    panel.show(banner(secondsLeft: 200))
    #expect(panel.panel.isVisible)
    panel.show(nil)
    #expect(!panel.panel.isVisible)
  }

  @Test
  internal func pressingTheButtonAsksForTheBreak() {
    let panel = WarningPanel()
    var asked = 0
    panel.onStoppingPoint = { asked += 1 }
    panel.show(banner(secondsLeft: 200))
    defer { panel.show(nil) }
    panel.stoppingPointButton.performClick(nil)
    #expect(asked == 1)
  }

  @Test
  internal func theButtonTakesTheFirstClickWithoutActivatingTheApp() {
    let panel = WarningPanel()
    #expect(panel.stoppingPointButton.acceptsFirstMouse(for: nil))
  }
}

private func banner(secondsLeft: Int) -> WarningBanner? {
  var warning = Warning()
  return warning.banner(for: .warning(remaining: .seconds(secondsLeft), rules: Rules()))
}
