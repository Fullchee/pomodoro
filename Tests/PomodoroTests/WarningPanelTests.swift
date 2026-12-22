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

  @Test
  internal func theOneMinuteWarningShowsTheStopNoteFieldThroughTheCountdown() {
    let panel = WarningPanel()
    panel.show(banner(secondsLeft: 200))
    #expect(panel.stopNoteField.isHidden)
    panel.show(banner(secondsLeft: 50))
    defer { panel.show(nil) }
    #expect(!panel.stopNoteField.isHidden)
    panel.show(banner(secondsLeft: 5))
    #expect(!panel.stopNoteField.isHidden)
  }

  @Test
  internal func returnSavesTheStopNoteOnce() {
    let panel = WarningPanel()
    var saved: [String] = []
    panel.onStopNote = { saved.append($0) }
    panel.show(banner(secondsLeft: 50))
    panel.stopNoteField.stringValue = "Parser half done"
    panel.stopNoteField.sendAction(panel.stopNoteField.action, to: panel.stopNoteField.target)
    panel.show(nil)
    #expect(saved == ["Parser half done"])
  }

  @Test
  internal func theBreakSavesANoteStillBeingTyped() {
    let panel = WarningPanel()
    var saved: [String] = []
    panel.onStopNote = { saved.append($0) }
    panel.show(banner(secondsLeft: 50))
    panel.stopNoteField.stringValue = "Parser half"
    panel.show(nil)
    panel.show(nil)
    #expect(saved == ["Parser half"])
    #expect(panel.stopNoteField.stringValue.isEmpty)
  }

  @Test
  internal func aSkippedNoteSavesNothing() {
    let panel = WarningPanel()
    var saved: [String] = []
    panel.onStopNote = { saved.append($0) }
    panel.show(banner(secondsLeft: 50))
    panel.stopNoteField.stringValue = "   "
    panel.show(nil)
    #expect(saved.isEmpty)
  }

  @Test
  internal func aClickInTheFieldCanTakeKeystrokes() {
    #expect(WarningPanel().panel.canBecomeKey)
  }
}

private func banner(secondsLeft: Int) -> WarningBanner? {
  var warning = Warning()
  return warning.banner(for: .warning(remaining: .seconds(secondsLeft), rules: Rules()))
}
