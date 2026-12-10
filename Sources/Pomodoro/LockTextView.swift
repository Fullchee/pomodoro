import AppKit

/// A text view with no context menu and no system text services, which activate other apps.
internal final class LockTextView: NSTextView {
  override internal static var defaultMenu: NSMenu? { nil }

  override internal init(frame: NSRect, textContainer: NSTextContainer?) {
    super.init(frame: frame, textContainer: textContainer)
    isAutomaticLinkDetectionEnabled = false
    isAutomaticDataDetectionEnabled = false
    usesFontPanel = false
    usesFindBar = false
    isAutomaticTextCompletionEnabled = false
    isAutomaticSpellingCorrectionEnabled = false
    isContinuousSpellCheckingEnabled = false
    writingToolsBehavior = .none
  }

  /// Builds the text storage and container, then runs the init above; a nil container leaves nothing to type into.
  override internal init(frame: NSRect) {
    super.init(frame: frame)
  }

  @available(*, unavailable)
  internal required init?(coder _: NSCoder) {
    preconditionFailure("the lock builds its text views in code")
  }

  /// The plain-text editor for the lock's text fields.
  internal static func makeFieldEditor() -> LockTextView {
    let editor = LockTextView(frame: .zero)
    editor.isFieldEditor = true
    editor.isRichText = false
    return editor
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
