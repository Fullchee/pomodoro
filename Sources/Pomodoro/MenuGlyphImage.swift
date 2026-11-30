import AppKit
import PomodoroCore

/// The menu bar's tomato-lock as template images, so macOS tints them for light and dark menu bars.
@MainActor
internal enum MenuGlyphImage {
  private static let locked = template(shackle: "M6 8 V5.4 A3 3 0 0 1 12 5.4 V8", label: "Break")
  /// Lifted, with the right leg free of the body.
  private static let open = template(shackle: "M6 7.2 V4.2 A3 3 0 0 1 12 4.2 V5", label: "Pomodoro")

  internal static func image(for glyph: MenuGlyph) -> NSImage {
    switch glyph {
    case .locked:
      locked

    case .open:
      open
    }
  }

  /// The same tomato body and see-through keyhole as App/AppIcon.svg, on an 18 pt canvas.
  private static func template(shackle: String, label: String) -> NSImage {
    let svg = """
      <svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 18 18">
        <mask id="keyhole">
          <rect width="18" height="18" fill="#fff"/>
          <circle cx="9" cy="10.6" r="1.35" fill="#000"/>
          <path d="M8.35 11.2 L7.9 14 H10.1 L9.65 11.2 Z" fill="#000"/>
        </mask>
        <path d="\(shackle)" fill="none" stroke="#000" stroke-width="1.6" stroke-linecap="round"/>
        <ellipse cx="9" cy="11.6" rx="6.6" ry="5.4" fill="#000" mask="url(#keyhole)"/>
      </svg>
      """
    guard let image = NSImage(data: Data(svg.utf8)) else {
      preconditionFailure("the glyph SVG is a constant that AppKit parses")
    }
    image.isTemplate = true
    image.accessibilityDescription = label
    return image
  }
}
