import AppKit

/// A plain-text field editor with no context menu and no system text services.
internal final class LockFieldEditor: NSTextView {
  override internal static var defaultMenu: NSMenu? { nil }

  override internal init(frame: NSRect, textContainer: NSTextContainer?) {
    super.init(frame: frame, textContainer: textContainer)
    isFieldEditor = true
    isRichText = false
    isAutomaticTextCompletionEnabled = false
    isAutomaticSpellingCorrectionEnabled = false
    isContinuousSpellCheckingEnabled = false
    writingToolsBehavior = .none
  }

  /// Builds the text storage and container, then runs the init above; a nil container leaves nothing to type into.
  override internal init(frame: NSRect) {
    super.init(frame: frame)
  }

  internal convenience init() {
    self.init(frame: .zero)
  }

  @available(*, unavailable)
  internal required init?(coder _: NSCoder) {
    preconditionFailure("the lock builds its field editor in code")
  }

  override internal func menu(for _: NSEvent) -> NSMenu? {
    nil
  }

  /// A force click opens Look Up, which activates another app.
  override internal func quickLook(with _: NSEvent) {
    // Dropped on purpose.
  }

  deinit {
    // Holds no state beyond the text view AppKit owns.
  }
}
