import AppKit
import PomodoroCore
import Testing

@testable import Pomodoro

@MainActor
@Suite
internal struct WarningPanelTests {
  @Test(arguments: [WarningLevel.notice, .urgent])
  internal func theFiveAndOneMinuteWarningsShowTheStoppingPointButton(level: WarningLevel) {
    let panel = WarningPanel()
    panel.show(level, remaining: .seconds(30))
    defer { panel.hide() }
    #expect(!panel.stoppingPointButton.isHidden)
    #expect(!panel.panel.ignoresMouseEvents)
  }

  @Test
  internal func theCountdownHidesTheButtonAndLetsClicksThrough() {
    let panel = WarningPanel()
    panel.show(.notice, remaining: .seconds(200))
    panel.show(.countdown, remaining: .seconds(5))
    defer { panel.hide() }
    #expect(panel.stoppingPointButton.isHidden)
    #expect(panel.panel.ignoresMouseEvents)
  }

  @Test
  internal func pressingTheButtonAsksForTheBreak() {
    let panel = WarningPanel()
    var asked = 0
    panel.onStoppingPoint = { asked += 1 }
    panel.show(.notice, remaining: .seconds(200))
    defer { panel.hide() }
    panel.stoppingPointButton.performClick(nil)
    #expect(asked == 1)
  }

  @Test
  internal func aDoubleClickAsksForTheBreakOnce() {
    let panel = WarningPanel()
    var asked = 0
    panel.onStoppingPoint = { asked += 1 }
    panel.show(.notice, remaining: .seconds(200))
    defer { panel.hide() }
    panel.stoppingPointButton.performClick(nil)
    panel.stoppingPointButton.performClick(nil)
    #expect(asked == 1)
  }

  @Test
  internal func theNextWarningOffersTheButtonAgain() {
    let panel = WarningPanel()
    var asked = 0
    panel.onStoppingPoint = { asked += 1 }
    panel.show(.notice, remaining: .seconds(200))
    panel.stoppingPointButton.performClick(nil)
    panel.hide()
    panel.show(.notice, remaining: .seconds(200))
    defer { panel.hide() }
    panel.stoppingPointButton.performClick(nil)
    #expect(asked == 2)
  }

  @Test
  internal func theButtonTakesTheFirstClickWithoutActivatingTheApp() {
    let panel = WarningPanel()
    #expect(panel.stoppingPointButton.acceptsFirstMouse(for: nil))
  }
}
