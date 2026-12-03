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
  internal func growsTallerForEachLineBreak() {
    let field = IntentionField(width: 200)
    field.stringValue = "focus"
    let oneLine = field.intrinsicContentSize.height
    field.stringValue = "focus\nthen ship"
    #expect(field.intrinsicContentSize.height > oneLine)
  }
}
