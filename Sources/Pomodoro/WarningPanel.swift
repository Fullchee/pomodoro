import AppKit
import PomodoroCore

/// A floating banner that never takes focus, so the warning can't steal keystrokes mid-sentence.
@MainActor
internal final class WarningPanel {
  /// Takes the first click, so the button works without activating the app or a focus click first.
  internal final class FirstClickButton: NSButton {
    override internal func acceptsFirstMouse(for _: NSEvent?) -> Bool {
      true
    }

    deinit {
      // Lives as long as the panel; nothing to release.
    }
  }

  private static let width: CGFloat = 420
  private static let initialHeight: CGFloat = 80
  private static let noticeHeight: CGFloat = 70
  private static let strongHeight: CGFloat = 100
  private static let countdownWidth: CGFloat = 520
  private static let cornerRadius: CGFloat = 14
  private static let noticeFontSize: CGFloat = 17
  private static let strongFontSize: CGFloat = 22
  private static let countdownFontSize: CGFloat = 34
  /// Centers the banner: half its width each side of the middle.
  private static let halves: CGFloat = 2
  /// Gap between the banner and the top of the visible screen.
  private static let topMargin: CGFloat = 24
  /// Extra height for the stopping-point button under the text.
  private static let buttonRowHeight: CGFloat = 36
  private static let rowSpacing: CGFloat = 8

  internal let panel: NSPanel
  private let field = NSTextField(labelWithString: "")
  private let gradient = CAGradientLayer()
  internal private(set) lazy var stoppingPointButton = FirstClickButton(
    title: "I'm at a good stopping point", target: self, action: #selector(stoppingPoint(_:))
  )
  /// Runs `pomo done`: the Break starts now and keeps its full length.
  internal var onStoppingPoint: () -> Void = {
    // Set by the app controller.
  }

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
    stoppingPointButton.bezelStyle = .push
    let rows = NSStackView(views: [field, stoppingPointButton])
    rows.orientation = .vertical
    rows.alignment = .centerX
    rows.spacing = Self.rowSpacing
    rows.translatesAutoresizingMaskIntoConstraints = false
    guard let content = panel.contentView else {
      preconditionFailure("a new NSPanel always has a content view")
    }
    content.wantsLayer = true
    content.layer?.cornerRadius = Self.cornerRadius
    content.layer?.masksToBounds = true
    gradient.startPoint = CGPoint(x: 0, y: 1)
    gradient.endPoint = CGPoint(x: 1, y: 0)
    content.layer?.insertSublayer(gradient, at: 0)
    content.addSubview(rows)
    NSLayoutConstraint.activate([
      rows.centerXAnchor.constraint(equalTo: content.centerXAnchor),
      rows.centerYAnchor.constraint(equalTo: content.centerYAnchor),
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
    gradient.colors = strong ? WarningGradient.strong : WarningGradient.calm
    let offers = level.offersStoppingPoint
    stoppingPointButton.isHidden = !offers
    // The whole banner catches clicks while the button shows; otherwise clicks pass through to the app below.
    panel.ignoresMouseEvents = !offers
    let size = NSSize(
      width: level == .countdown ? Self.countdownWidth : Self.width,
      height: (strong ? Self.strongHeight : Self.noticeHeight) + (offers ? Self.buttonRowHeight : 0)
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
    gradient.frame = NSRect(origin: .zero, size: size)
    panel.orderFrontRegardless()
  }

  internal func hide() {
    panel.orderOut(nil)
    stoppingPointButton.isEnabled = true
  }

  /// One press per warning: a second `done` would be refused with `.notWorking` and pop an alert over the Break.
  @objc
  private func stoppingPoint(_: NSButton) {
    stoppingPointButton.isEnabled = false
    onStoppingPoint()
  }

  deinit {
    // Lives as long as the app; nothing to release.
  }
}
