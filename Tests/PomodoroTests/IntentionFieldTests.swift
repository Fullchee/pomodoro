import AppKit
import Testing

@testable import Pomodoro

@MainActor
@Suite
internal struct IntentionFieldTests {
  @Test
  internal func growsTallerForTextThatWraps() {
    let field = IntentionField(width: 200)
    field.stringValue = "focus"
    let oneLine = field.intrinsicContentSize.height
    field.stringValue = String(repeating: "write the intention ", count: 10)
    #expect(field.intrinsicContentSize.height > oneLine)
  }

  @Test
  internal func growsTallerWhileTyping() throws {
    let field = IntentionField(width: 200)
    let frame = NSRect(x: 0, y: 0, width: 300, height: 300)
    let window = NSWindow(contentRect: frame, styleMask: [], backing: .buffered, defer: true)
    window.contentView?.addSubview(field)
    window.makeFirstResponder(field)
    let oneLine = field.intrinsicContentSize.height
    let editor = try #require(field.currentEditor() as? NSTextView)
    editor.insertText(String(repeating: "write the intention ", count: 10), replacementRange: editor.selectedRange())
    #expect(field.intrinsicContentSize.height > oneLine)
  }

  @Test(arguments: [
    (#selector(NSResponder.insertNewline(_:)), NSEvent.ModifierFlags.shift, true),
    (#selector(NSResponder.insertNewline(_:)), NSEvent.ModifierFlags(), false),
    (#selector(NSResponder.insertTab(_:)), .shift, false),
  ])
  internal func onlyShiftReturnInsertsALineBreak(selector: Selector, modifiers: NSEvent.ModifierFlags, inserts: Bool) {
    #expect(IntentionPrompt.insertsLineBreak(selector, modifiers: modifiers) == inserts)
  }

  @Test
  internal func growsTallerForEachLineBreak() {
    let field = IntentionField(width: 200)
    field.stringValue = "focus"
    let oneLine = field.intrinsicContentSize.height
    field.stringValue = "focus\nthen ship"
    #expect(field.intrinsicContentSize.height > oneLine)
  }
}
