import AppKit
import Testing

@testable import Pomodoro

@MainActor
@Suite
internal struct LockTextViewTests {
  @Test
  internal func keepsTypedText() {
    let editor = LockTextView.makeFieldEditor()
    editor.insertText("focus", replacementRange: NSRange(location: NSNotFound, length: 0))
    #expect(editor.string == "focus")
  }

  @Test
  internal func keepsLockSettings() {
    let editor = LockTextView.makeFieldEditor()
    #expect(editor.isFieldEditor)
    #expect(!editor.isRichText)
    #expect(!editor.isContinuousSpellCheckingEnabled)
  }

  @Test
  internal func hasNoContextMenu() {
    #expect(LockTextView.defaultMenu == nil)
  }
}
