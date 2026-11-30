import AppKit
import PomodoroCore

/// A floating banner that never takes focus, so the warning can't steal keystrokes mid-sentence.
@MainActor
final class WarningPanel {
  private let panel: NSPanel
  private let field = NSTextField(labelWithString: "")

  init() {
    panel = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: 420, height: 80),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    panel.level = .statusBar
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    panel.isOpaque = false
    panel.hasShadow = true
    panel.ignoresMouseEvents = true
    field.textColor = .white
    field.alignment = .center
    field.isSelectable = false
    field.translatesAutoresizingMaskIntoConstraints = false
    let content = panel.contentView!
    content.wantsLayer = true
    content.layer?.cornerRadius = 14
    content.addSubview(field)
    NSLayoutConstraint.activate([
      field.centerXAnchor.constraint(equalTo: content.centerXAnchor),
      field.centerYAnchor.constraint(equalTo: content.centerYAnchor),
    ])
  }

  func show(_ level: WarningLevel, remaining: Duration) {
    guard let text = Display.warningText(level, remaining: remaining) else { return hide() }
    field.stringValue = text
    let strong = level >= .urgent
    field.font = .systemFont(ofSize: level == .countdown ? 34 : strong ? 22 : 17, weight: .semibold)
    panel.contentView?.layer?.backgroundColor =
      (strong ? NSColor.systemRed : NSColor(calibratedWhite: 0.15, alpha: 0.92)).cgColor
    let size = NSSize(width: level == .countdown ? 520 : 420, height: strong ? 100 : 70)
    if let screen = NSScreen.main {
      let frame = screen.visibleFrame
      panel.setFrame(
        NSRect(x: frame.midX - size.width / 2, y: frame.maxY - size.height - 24, width: size.width, height: size.height),
        display: true)
    }
    panel.orderFrontRegardless()
  }

  func hide() {
    panel.orderOut(nil)
  }
}
