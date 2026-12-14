import AppKit
import PomodoroCore

/// A small label in the top-right corner that shows the running session's intention.
///
/// It never takes focus. A click opens its Jira ticket, if it has one; otherwise clicks pass through.
@MainActor
internal final class IntentionBadge {
  /// Catches clicks without making the app active, so typing elsewhere keeps its focus.
  private final class ClickView: NSView {
    var onClick: (() -> Void)?

    override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
      true
    }

    override func mouseDown(with _: NSEvent) {
      onClick?()
    }

    override func resetCursorRects() {
      if onClick != nil { addCursorRect(bounds, cursor: .pointingHand) }
    }

    deinit {
      // Lives as long as the badge; nothing to release.
    }
  }

  private static let maxTextWidth: CGFloat = 320
  /// Padding goes on both sides of the text.
  private static let sides: CGFloat = 2
  private static let horizontalPadding: CGFloat = 10
  private static let verticalPadding: CGFloat = 5
  private static let cornerRadius: CGFloat = 8
  private static let fontSize: CGFloat = 12
  /// Gap between the badge and the top-right corner of the visible screen.
  private static let margin: CGFloat = 8

  private let panel: NSPanel
  private let field = NSTextField(labelWithString: "")
  private let gradient = CAGradientLayer()
  private let clickView = ClickView()
  private var shown: (text: String, link: URL?)?

  internal init() {
    panel = NSPanel(
      contentRect: .zero,
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: true
    )
    panel.level = .statusBar
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    panel.isOpaque = false
    panel.hasShadow = true
    panel.becomesKeyOnlyIfNeeded = true
    field.textColor = .white
    field.font = .systemFont(ofSize: Self.fontSize, weight: .medium)
    field.lineBreakMode = .byTruncatingTail
    field.isSelectable = false
    clickView.wantsLayer = true
    clickView.layer?.cornerRadius = Self.cornerRadius
    clickView.layer?.masksToBounds = true
    gradient.startPoint = CGPoint(x: 0, y: 1)
    gradient.endPoint = CGPoint(x: 1, y: 0)
    gradient.colors = WarningGradient.calm
    clickView.layer?.insertSublayer(gradient, at: 0)
    clickView.addSubview(field)
    panel.contentView = clickView
  }

  /// Shows the text, or hides the badge when nil.
  ///
  /// A link makes the badge clickable.
  internal func show(_ text: String?, link: URL?) {
    guard let text else {
      hide()
      return
    }
    // The poll calls this four times a second, so skip the layout when nothing changed.
    if let shown, shown.text == text, shown.link == link {
      return
    }
    shown = (text, link)
    field.stringValue = text
    field.toolTip = link.map { "Open \($0.absoluteString)" } ?? text
    clickView.onClick = link.map { url in { NSWorkspace.shared.open(url) } }
    panel.ignoresMouseEvents = link == nil
    layOut()
    panel.orderFrontRegardless()
  }

  internal func hide() {
    shown = nil
    panel.orderOut(nil)
  }

  private func layOut() {
    let textSize = field.intrinsicContentSize
    let textWidth = min(textSize.width, Self.maxTextWidth)
    let size = NSSize(
      width: textWidth + Self.horizontalPadding * Self.sides,
      height: textSize.height + Self.verticalPadding * Self.sides
    )
    field.frame = NSRect(x: Self.horizontalPadding, y: Self.verticalPadding, width: textWidth, height: textSize.height)
    gradient.frame = NSRect(origin: .zero, size: size)
    guard let screen = NSScreen.main else {
      return
    }
    let visible = screen.visibleFrame
    panel.setFrame(
      NSRect(
        x: visible.maxX - size.width - Self.margin,
        y: visible.maxY - size.height - Self.margin,
        width: size.width,
        height: size.height
      ),
      display: true
    )
    panel.invalidateCursorRects(for: clickView)
  }

  deinit {
    // Lives as long as the app; nothing to release.
  }
}
