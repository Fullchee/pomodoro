import AppKit
import Testing

@testable import Pomodoro

@MainActor
@Suite
internal struct LockFieldEditorTests {
  @Test
  internal func keepsTypedText() {
    let editor = LockFieldEditor()
    editor.insertText("focus", replacementRange: NSRange(location: NSNotFound, length: 0))
    #expect(editor.string == "focus")
  }

  @Test
  internal func keepsLockSettings() {
    let editor = LockFieldEditor()
    #expect(editor.isFieldEditor)
    #expect(!editor.isRichText)
    #expect(!editor.isContinuousSpellCheckingEnabled)
  }

  @Test
  internal func hasNoContextMenu() {
    #expect(LockFieldEditor.defaultMenu == nil)
  }
}
