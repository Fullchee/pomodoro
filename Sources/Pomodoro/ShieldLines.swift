import AppKit

/// The heading, timer, detail and note labels on each shield.
@MainActor
internal enum ShieldLines {
  private static let headingFontSize: CGFloat = 28
  private static let timerFontSize: CGFloat = 96
  private static let detailFontSize: CGFloat = 24
  private static let noteFontSize: CGFloat = 20

  internal static func makeFields() -> [NSTextField] {
    [headingFontSize, timerFontSize, detailFontSize, noteFontSize].map { size in
      let field = NSTextField(labelWithString: "")
      field.font = .systemFont(ofSize: size, weight: size == timerFontSize ? .light : .semibold)
      field.textColor = .white
      // Selectable text opens Look Up, which activates another app.
      field.isSelectable = false
      field.alignment = .center
      return field
    }
  }
}
