import AppKit

/// A text field that wraps its text and grows taller as the text needs more lines.
internal final class IntentionField: NSTextField {
  private let width: CGFloat

  override internal var intrinsicContentSize: NSSize {
    let unbounded = NSRect(x: 0, y: 0, width: width, height: .greatestFiniteMagnitude)
    return NSSize(width: NSView.noIntrinsicMetric, height: textCell.cellSize(forBounds: unbounded).height)
  }

  /// `init(frame:)` always gives an `NSTextField` its text cell.
  private var textCell: NSCell {
    guard let cell else {
      preconditionFailure("an NSTextField always has a cell")
    }
    return cell
  }

  internal init(width: CGFloat) {
    self.width = width
    super.init(frame: .zero)
    usesSingleLineMode = false
    textCell.wraps = true
    textCell.isScrollable = false
    lineBreakMode = .byWordWrapping
    widthAnchor.constraint(equalToConstant: width).isActive = true
  }

  @available(*, unavailable)
  internal required init?(coder _: NSCoder) {
    preconditionFailure("the lock builds its intention field in code")
  }

  /// The cell holds the typed text only after `validateEditing`, and its size comes from that text.
  override internal func textDidChange(_ notification: Notification) {
    super.textDidChange(notification)
    validateEditing()
    invalidateIntrinsicContentSize()
  }

  deinit {
    // Holds no state beyond the field AppKit owns.
  }
}
