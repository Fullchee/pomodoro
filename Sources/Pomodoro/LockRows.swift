import AppKit

/// The break lock's prompt rows share one look.
@MainActor
internal enum LockRows {
  private static let promptFontSize: CGFloat = 20
  private static let itemSpacing: CGFloat = 8
  private static let rowSpacing: CGFloat = 12

  internal static func prompt(_ text: String) -> NSTextField {
    let label = NSTextField(labelWithString: text)
    label.font = .systemFont(ofSize: promptFontSize, weight: .medium)
    label.textColor = .white
    // Selectable text opens Look Up, which activates another app.
    label.isSelectable = false
    return label
  }

  internal static func row(_ views: [NSView]) -> NSStackView {
    let row = NSStackView(views: views)
    row.orientation = .horizontal
    row.spacing = itemSpacing
    return row
  }

  internal static func column(_ views: [NSView]) -> NSStackView {
    let column = NSStackView(views: views)
    column.orientation = .vertical
    column.alignment = .centerX
    column.spacing = rowSpacing
    return column
  }
}
