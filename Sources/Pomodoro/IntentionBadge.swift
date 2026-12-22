import AppKit
import PomodoroCore

/// A small label that shows the running session's minutes left and intention, top right until you drag it.
///
/// It never takes focus. A drag moves it for the rest of the app's run. A click opens its Jira ticket, if it has one.
@MainActor
internal final class IntentionBadge {
  /// Catches clicks and drags without making the app active, so typing elsewhere keeps its focus.
  internal final class ClickView: NSView {
    internal var onClick: (() -> Void)?
    internal var onMoved: (() -> Void)?
    /// The mouse and window origin at mouse-down, in screen points.
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?
    private var dragged = false

    override internal func acceptsFirstMouse(for _: NSEvent?) -> Bool {
      true
    }

    override internal func mouseDown(with event: NSEvent) {
      guard let window = event.window else {
        return
      }
      dragStart = (window.convertPoint(toScreen: event.locationInWindow), window.frame.origin)
      dragged = false
    }

    override internal func mouseDragged(with event: NSEvent) {
      guard let window = event.window, let dragStart else {
        return
      }
      let mouse = window.convertPoint(toScreen: event.locationInWindow)
      let (start, origin) = dragStart
      window.setFrameOrigin(NSPoint(x: origin.x + mouse.x - start.x, y: origin.y + mouse.y - start.y))
      dragged = true
    }

    override internal func mouseUp(with _: NSEvent) {
      dragStart = nil
      if dragged { onMoved?() } else { onClick?() }
    }

    override internal func resetCursorRects() {
      addCursorRect(bounds, cursor: onClick == nil ? .openHand : .pointingHand)
    }

    deinit {
      // Lives as long as the badge; nothing to release.
    }
  }

  /// What the badge last drew, so an unchanged poll skips the layout.
  private struct Shown: Equatable {
    let text: String
    let link: URL?
    let stopNote: String?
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

  internal let panel: NSPanel
  internal let field = NSTextField(labelWithString: "")
  private let gradient = CAGradientLayer()
  internal let clickView = ClickView()
  private var shown: Shown?
  /// The badge's top-right corner after a drag; nil keeps it in the screen's top-right corner.
  private var dragAnchor: NSPoint?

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
    clickView.onMoved = { [weak self] in
      guard let self else {
        return
      }
      dragAnchor = NSPoint(x: panel.frame.maxX, y: panel.frame.maxY)
    }
  }

  /// A screen unplugged since the drag would leave the badge out of sight.
  private static func onAScreen(_ point: NSPoint) -> NSPoint? {
    NSScreen.screens.contains { $0.frame.insetBy(dx: -1, dy: -1).contains(point) } ? point : nil
  }

  private static func screenCorner() -> NSPoint? {
    NSScreen.main.map { NSPoint(x: $0.visibleFrame.maxX - margin, y: $0.visibleFrame.maxY - margin) }
  }

  /// Shows the text, or hides the badge when nil.
  ///
  /// A link makes the badge clickable. The Stop note from the run before shows in the tooltip.
  internal func show(_ text: String?, link: URL?, stopNote: String?) {
    guard let text else {
      hide()
      return
    }
    // The poll calls this four times a second, so skip the layout when nothing changed.
    let next = Shown(text: text, link: link, stopNote: stopNote)
    if shown == next {
      return
    }
    shown = next
    field.stringValue = text
    field.toolTip = [link.map { "Open \($0.absoluteString)" } ?? text, stopNote.map { "Where I stopped: \($0)" }]
      .compactMap(\.self).joined(separator: "\n")
    clickView.onClick = link.map { url in { NSWorkspace.shared.open(url) } }
    layOut()
    panel.orderFrontRegardless()
  }

  internal func hide() {
    shown = nil
    panel.orderOut(nil)
  }

  private func layOut() {
    // A truncating label's intrinsic width leaves out the cell's padding, so it always cut the text short.
    let textSize = field.fittingSize
    let textWidth = min(textSize.width, Self.maxTextWidth)
    let size = NSSize(
      width: textWidth + Self.horizontalPadding * Self.sides,
      height: textSize.height + Self.verticalPadding * Self.sides
    )
    field.frame = NSRect(x: Self.horizontalPadding, y: Self.verticalPadding, width: textWidth, height: textSize.height)
    gradient.frame = NSRect(origin: .zero, size: size)
    guard let topRight = dragAnchor.flatMap(Self.onAScreen) ?? Self.screenCorner() else {
      return
    }
    panel.setFrame(
      NSRect(x: topRight.x - size.width, y: topRight.y - size.height, width: size.width, height: size.height),
      display: true
    )
    panel.invalidateCursorRects(for: clickView)
  }

  deinit {
    // Lives as long as the app; nothing to release.
  }
}
