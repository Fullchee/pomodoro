import AppKit
import Testing

@testable import Pomodoro

extension NSView {
  /// Every button inside, hidden ones included.
  internal var buttons: [NSButton] {
    subviews.flatMap { child in (child as? NSButton).map { [$0] } ?? child.buttons }
  }

  /// The labels, fields and button titles a person would see inside.
  internal var visibleTexts: [String] {
    guard !isHidden else {
      return []
    }
    if let button = self as? NSButton {
      return [button.title]
    }
    if let field = self as? NSTextField {
      return [field.stringValue]
    }
    return subviews.flatMap(\.visibleTexts)
  }

  /// The Day timeline's drawing inside, hidden or not.
  internal var dayCanvas: LockDayCanvas? {
    self as? LockDayCanvas ?? subviews.lazy.compactMap(\.dayCanvas).first
  }

  /// The text field inside with this placeholder, hidden or not.
  internal func textField(placeholder: String) -> NSTextField? {
    if let field = self as? NSTextField, field.placeholderString == placeholder {
      return field
    }
    return subviews.lazy.compactMap { $0.textField(placeholder: placeholder) }.first
  }

  /// Clicks the visible button with this title.
  internal func click(_ title: String) throws {
    let button = try #require(buttons.first { $0.title == title && !$0.isHiddenOrHasHiddenAncestor })
    button.performClick(nil)
  }
}
