import AppKit
import PomodoroCore
import Testing

@testable import Pomodoro

/// Where the keyboard goes on a lock, and what an unfinished edit does when the phase changes.
extension LockContentTests {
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
}
