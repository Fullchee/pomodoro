import AppKit
import PomodoroCore

/// A floating banner that never takes focus, so the warning can't steal keystrokes mid-sentence.
@MainActor
internal final class WarningPanel {
  private static let width: CGFloat = 420
  private static let initialHeight: CGFloat = 80
  private static let noticeHeight: CGFloat = 70
  private static let strongHeight: CGFloat = 100
  private static let countdownWidth: CGFloat = 520
  private static let cornerRadius: CGFloat = 14
  private static let noticeFontSize: CGFloat = 17
  private static let strongFontSize: CGFloat = 22
  private static let countdownFontSize: CGFloat = 34
  private static let calmWhite: CGFloat = 0.15
  private static let calmAlpha: CGFloat = 0.92
  /// Centers the banner: half its width each side of the middle.
  private static let halves: CGFloat = 2
  /// Gap between the banner and the top of the visible screen.
  private static let topMargin: CGFloat = 24

  private let panel: NSPanel
  private let field = NSTextField(labelWithString: "")

  internal init() {
    panel = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: Self.width, height: Self.initialHeight),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: true
    )
    panel.level = .statusBar
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    panel.isOpaque = false
    panel.hasShadow = true
    panel.ignoresMouseEvents = true
    field.textColor = .white
    field.alignment = .center
    field.isSelectable = false
    field.translatesAutoresizingMaskIntoConstraints = false
    guard let content = panel.contentView else {
      preconditionFailure("a new NSPanel always has a content view")
    }
    content.wantsLayer = true
    content.layer?.cornerRadius = Self.cornerRadius
    content.addSubview(field)
    NSLayoutConstraint.activate([
      field.centerXAnchor.constraint(equalTo: content.centerXAnchor),
      field.centerYAnchor.constraint(equalTo: content.centerYAnchor),
    ])
  }

  internal func show(_ level: WarningLevel, remaining: Duration) {
    guard let text = Display.warningText(level, remaining: remaining) else {
      hide()
      return
    }
    field.stringValue = text
    let strong = level >= .urgent
    let fontSize = level == .countdown ? Self.countdownFontSize : strong ? Self.strongFontSize : Self.noticeFontSize
    field.font = .systemFont(ofSize: fontSize, weight: .semibold)
    panel.contentView?.layer?.backgroundColor =
      (strong ? NSColor.systemRed : NSColor(calibratedWhite: Self.calmWhite, alpha: Self.calmAlpha)).cgColor
    let size = NSSize(
      width: level == .countdown ? Self.countdownWidth : Self.width,
      height: strong ? Self.strongHeight : Self.noticeHeight
    )
    if let screen = NSScreen.main {
      let frame = screen.visibleFrame
      panel.setFrame(
        NSRect(
          x: frame.midX - size.width / Self.halves,
          y: frame.maxY - size.height - Self.topMargin,
          width: size.width,
          height: size.height
        ),
        display: true
      )
    }
    panel.orderFrontRegardless()
  }

  internal func hide() {
    panel.orderOut(nil)
  }

  deinit {
    // Lives as long as the app; nothing to release.
  }
}
