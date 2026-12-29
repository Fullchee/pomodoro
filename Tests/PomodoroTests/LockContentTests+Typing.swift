import AppKit
import PomodoroCore
import Testing

@testable import Pomodoro

/// Where the keyboard goes on a lock, and what an unfinished edit does when the phase changes.
extension LockContentTests {
  /// Clicks the empty top of the Day timeline, which opens a new section in the editor.
  private func clickTopOfDay(in window: NSWindow) throws {
    let canvas = try #require(first.dayCanvas)
    let point = canvas.convert(canvas.bounds.origin, to: nil)
    canvas.mouseDown(with: try mouse(.leftMouseDown, at: point, in: window))
    canvas.mouseUp(with: try mouse(.leftMouseUp, at: point, in: window))
  }

  private func mouse(_ type: NSEvent.EventType, at point: NSPoint, in window: NSWindow) throws -> NSEvent {
    try #require(
      NSEvent.mouseEvent(
        with: type,
        location: point,
        modifierFlags: [],
        timestamp: 0,
        windowNumber: window.windowNumber,
        context: nil,
        eventNumber: 0,
        clickCount: 1,
        pressure: 1
      )
    )
  }

  @Test
  internal func focusSelectsThePrefillButNotTypedWords() throws {
    let window = window(showing: first)
    defer { window.close() }
    content.fill([first])
    content.show(Self.startLock)
    let field = try typingField()
    window.makeFirstResponder(field)
    #expect(field.currentEditor()?.selectedRange == NSRange(location: 0, length: 5))
    field.stringValue = "Half typed"
    window.makeFirstResponder(nil)
    window.makeFirstResponder(field)
    #expect(field.currentEditor()?.selectedRange == NSRange(location: 10, length: 0))
  }

  @Test
  internal func anOpenedNoteCanBePutAwayInTheIntentionPhase() throws {
    content.fill([first])
    content.show(Self.breakLock(.rest))
    try first.click("Stand-up note")
    content.show(Self.breakLock(.intention))
    try first.click("Hide stand-up note")
    #expect(Set(["Stand-up note", "Copy for Slack"]).isDisjoint(with: first.visibleTexts))
  }

  @Test
  internal func aNoteBeingTypedWhenTheReviewRunsOutStaysUntilTypingPauses() {
    let window = window(showing: first)
    content.fill([first])
    content.show(Self.breakLock(.review))
    window.makeFirstResponder(standup.note.textView)
    standup.note.textView.insertText("Shipped", replacementRange: NSRange(location: 0, length: 0))
    content.show(Self.breakLock(.rest))
    #expect(first.visibleTexts.contains("Copy for Slack"))
    #expect(window.firstResponder === standup.note.textView)
    standup.note.typedAt = .distantPast
    content.show(Self.breakLock(.rest))
    #expect(!first.visibleTexts.contains("Copy for Slack"))
  }

  @Test(arguments: ["Rest", "Hide stand-up note"])
  internal func aClickPutsAwayANoteBeingTyped(button: String) throws {
    let window = window(showing: first)
    content.fill([first])
    content.show(Self.breakLock(.review))
    window.makeFirstResponder(standup.note.textView)
    standup.note.textView.insertText("Shipped", replacementRange: NSRange(location: 0, length: 0))
    if button != "Rest" { content.show(Self.breakLock(.rest)) }
    try first.click(button)
    content.show(Self.breakLock(.rest))
    #expect(!first.visibleTexts.contains("Copy for Slack"))
  }

  @Test
  internal func anOpenSectionKeepsTheDayAndKeyboardUntilItCloses() throws {
    let window = window(showing: first)
    content.fill([first])
    content.show(Self.breakLock(.review))
    try clickTopOfDay(in: window)
    let label = try #require(first.textField(placeholder: "Label"))
    #expect(content.typingView?.isDescendant(of: label) == true)
    content.show(Self.breakLock(.rest))
    #expect(first.visibleTexts.contains("Today's sessions"))
    content.show(Self.breakLock(.intention))
    #expect(content.typingView?.isDescendant(of: label) == true)
    timeline.cancel()
    content.show(Self.breakLock(.intention))
    #expect(!first.visibleTexts.contains("Today's sessions"))
  }

  @Test
  internal func aHalfTypedEventKeepsTheDayOnlyOnItsOwnLock() throws {
    content.fill([first])
    content.show(Self.breakLock(.review))
    try #require(first.textField(placeholder: "New event")).stringValue = "Dentist"
    content.show(Self.breakLock(.rest))
    #expect(first.visibleTexts.contains("Dentist"))
    content.show(nil)
    content.show(Self.breakLock(.rest))
    #expect(!first.visibleTexts.contains("Dentist"))
  }

  @Test
  internal func restPutsAwayAnUnfinishedDayEdit() throws {
    content.fill([first])
    content.show(Self.breakLock(.review))
    try #require(first.textField(placeholder: "New event")).stringValue = "Dentist"
    try first.click("Rest")
    content.show(Self.breakLock(.rest))
    #expect(!first.visibleTexts.contains("Dentist"))
  }
}
