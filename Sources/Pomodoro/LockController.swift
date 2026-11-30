import AppKit
import PomodoroCore

/// The break lock, built exactly as the `prototype/lock-probe` run proved:
/// one shield-level window per screen, kiosk options, a key event tap and a front check.
@MainActor
internal final class LockController {
  private static let shieldRed: CGFloat = 0.08
  private static let shieldGreen: CGFloat = 0.1
  private static let shieldBlue: CGFloat = 0.14
  private static let headingFontSize: CGFloat = 28
  private static let timerFontSize: CGFloat = 96
  private static let detailFontSize: CGFloat = 24
  private static let noteFontSize: CGFloat = 20
  private static let lineSpacing: CGFloat = 20

  internal private(set) var isLocked = false
  private var windows: [ShieldWindow] = []
  private var lineFields: [[NSTextField]] = []
  private var checkInRows: [NSStackView] = []
  private var lines: [String] = []
  private var checkInShown = false
  private var extendButtons: [NSButton] = []
  private var extendTitle: String?
  private let tap = KeyTap()
  private let picker = CheckInPicker()
  private let prompt = IntentionPrompt()
  private var selfTestRun = 0
  private var selfTestCompletions: [@MainActor ([SelfTestFailure]) -> Void] = []
  private var observers: [any NSObjectProtocol] = []

  /// Tamper trigger 6.
  ///
  /// M4 sends these to the daemon's tamper log.
  internal var onEscape: (String) -> Void = { _ in
    // Escapes before the app sets a handler go unreported.
  }
  /// Tamper trigger 7.
  internal var onSelfTestFailed: ([SelfTestFailure]) -> Void = { _ in
    // Failures before the app sets a handler go unreported.
  }
  /// A Storm to Sun score, or nil for Skip.
  internal var onCheckIn: (Int?) -> Void {
    get { picker.onPick }
    set { picker.onPick = newValue }
  }

  /// Ends the break with an extension.
  internal var onExtend: () -> Void = {
    // Clicks before the app sets a handler go nowhere.
  }

  /// The next section's intention, typed on the lock.
  internal var onIntention: (String) -> Void {
    get { prompt.onIntention }
    set { prompt.onIntention = newValue }
  }
  /// The answer to "Did you do it?".
  internal var onReview: (SectionReview) -> Void {
    get { prompt.onReview }
    set { prompt.onReview = newValue }
  }

  internal init() {
    observeEscapes()
  }

  /// Called every tick during a break.
  ///
  /// Activation is async, so the front check starts on the tick after the lock.
  internal func lock(lines: [String]) {
    self.lines = lines
    guard !isLocked else {
      update(lines: lines)
      checkFront()
      return
    }
    isLocked = true
    NSApp.setActivationPolicy(.regular)
    applyKiosk()
    buildShields(visible: true)
    if !tap.start() { onSelfTestFailed([.tapOff]) }
    NSApp.activate(ignoringOtherApps: true)
  }

  internal func update(lines: [String]) {
    self.lines = lines
    for fields in lineFields {
      for (field, text) in zip(fields, lines + Array(repeating: "", count: max(fields.count - lines.count, 0))) {
        field.stringValue = text
      }
    }
  }

  /// Shows the Check-in picker on every screen while one is due.
  internal func showCheckIn(_ due: Bool) {
    checkInShown = due
    for row in checkInRows {
      row.isHidden = !due
    }
  }

  /// Shows the extend button on every screen with this title, or hides it for nil.
  internal func showExtend(_ title: String?) {
    extendTitle = title
    for button in extendButtons {
      button.title = title ?? ""
      button.isHidden = title == nil
    }
  }

  /// `review` is the section to ask "Did you do it?" about, or nil once answered.
  internal func showPrompts(review: String?, intentionDue: Bool, prefill: String?) {
    let wasAsking = prompt.isAskingForIntention
    prompt.show(review: review, intentionDue: intentionDue, prefill: prefill)
    unsafe KeyTap.allowsTyping = prompt.isAskingForIntention
    if prompt.isAskingForIntention, !wasAsking { focusPrompt() }
  }

  internal func unlock() {
    guard isLocked else {
      return
    }
    isLocked = false
    unsafe KeyTap.allowsTyping = false
    prompt.show(review: nil, intentionDue: false, prefill: nil)
    tap.stop()
    removeShields()
    NSApp.presentationOptions = []
    NSApp.setActivationPolicy(.accessory)
  }

  /// Shows a 1-second invisible lock and checks every screen is covered and the tap is on.
  ///
  /// A newer run replaces the shields of one in flight, so only the newest run checks and reports to every caller.
  internal func runSelfTest(completion: @escaping @MainActor ([SelfTestFailure]) -> Void) {
    selfTestCompletions.append(completion)
    guard !isLocked else {
      finishSelfTest()
      return
    }
    selfTestRun += 1
    let run = selfTestRun
    buildShields(visible: false)
    tap.start()
    Task { @MainActor in
      try? await Task.sleep(for: .seconds(1))
      guard run == self.selfTestRun else {
        return
      }
      // A break that starts mid-test replaces these windows, so the check then covers the real lock.
      self.finishSelfTest()
      if !self.isLocked {
        self.tap.stop()
        self.removeShields()
      }
    }
  }

  private func finishSelfTest() {
    let failures = SelfTest.check(
      screens: NSScreen.screens.map(\.frame),
      shields: windows.filter(\.isVisible).map(\.frame),
      tapEnabled: tap.isEnabled
    )
    if !failures.isEmpty { onSelfTestFailed(failures) }
    let completions = selfTestCompletions
    selfTestCompletions = []
    for completion in completions {
      completion(failures)
    }
  }

  /// Catches a lost front that no notification reported.
  private func checkFront() {
    if !NSApp.isActive { reclaimFront("app inactive at tick") }
  }

  private func applyKiosk() {
    NSApp.presentationOptions = [
      .hideDock, .hideMenuBar, .disableProcessSwitching, .disableForceQuit,
      .disableSessionTermination, .disableAppleMenu, .disableHideApplication,
    ]
  }

  private func reclaimFront(_ reason: String) {
    onEscape(reason)
    NSApp.activate(ignoringOtherApps: true)
    for window in windows {
      window.makeKeyAndOrderFront(nil)
    }
    focusPrompt()
    applyKiosk()
  }

  /// The prompt sits on the first shield, so that window must be key for typing to reach the field.
  private func focusPrompt() {
    guard isLocked, let window = windows.first else {
      return
    }
    window.makeKeyAndOrderFront(nil)
    if prompt.isAskingForIntention { window.makeFirstResponder(prompt.field) }
  }

  private func buildShields(visible: Bool) {
    removeShields()
    for screen in NSScreen.screens {
      let window = ShieldWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
      window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
      window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
      window.backgroundColor = NSColor(
        calibratedRed: Self.shieldRed,
        green: Self.shieldGreen,
        blue: Self.shieldBlue,
        alpha: 1
      )
      window.isReleasedWhenClosed = false
      if visible {
        lineFields.append(addLines(to: window, withPrompt: windows.isEmpty))
        window.setFrame(screen.frame, display: true)
        window.makeKeyAndOrderFront(nil)
      } else {
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.setFrame(screen.frame, display: false)
        window.orderFrontRegardless()
      }
      windows.append(window)
    }
    update(lines: lines)
    focusPrompt()
  }

  private func removeShields() {
    for window in windows {
      window.orderOut(nil)
    }
    windows = []
    lineFields = []
    checkInRows = []
    extendButtons = []
  }

  private func addLines(to window: NSWindow, withPrompt: Bool) -> [NSTextField] {
    let sizes = [Self.headingFontSize, Self.timerFontSize, Self.detailFontSize, Self.noteFontSize]
    let fields = sizes.map { size in
      let field = NSTextField(labelWithString: "")
      field.font = .systemFont(ofSize: size, weight: size == Self.timerFontSize ? .light : .semibold)
      field.textColor = .white
      // Selectable text opens Look Up, which activates another app.
      field.isSelectable = false
      field.alignment = .center
      return field
    }
    let checkIn = picker.makeRow()
    checkIn.isHidden = !checkInShown
    checkInRows.append(checkIn)
    let prompts: [NSView] = withPrompt ? [prompt.reviewRow, prompt.intentionRow] : []
    let extend = NSButton(title: extendTitle ?? "", target: self, action: #selector(extend(_:)))
    extend.isHidden = extendTitle == nil
    extendButtons.append(extend)
    let stack = NSStackView(views: fields + [checkIn] + prompts + [extend])
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = Self.lineSpacing
    stack.translatesAutoresizingMaskIntoConstraints = false
    guard let content = window.contentView else {
      preconditionFailure("a new NSWindow always has a content view")
    }
    content.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.centerXAnchor.constraint(equalTo: content.centerXAnchor),
      stack.centerYAnchor.constraint(equalTo: content.centerYAnchor),
    ])
    return fields
  }

  @objc
  private func extend(_: NSButton) {
    // Hidden until the daemon answers, so a double-click can't spend two extensions.
    showExtend(nil)
    onExtend()
  }

  private func observeEscapes() {
    let workspace = NSWorkspace.shared.notificationCenter
    observe(workspace, NSWorkspace.didActivateApplicationNotification) { note in
      let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
      let name = app?.bundleIdentifier ?? "unknown app"
      let pid = app?.processIdentifier
      MainActor.assumeIsolated {
        guard self.isLocked, pid != getpid() else {
          return
        }
        self.reclaimFront("app activated: \(name)")
      }
    }
    observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { _ in
      MainActor.assumeIsolated {
        if self.isLocked { self.onEscape("session resigned: user switch or login window") }
      }
    }
    observe(NotificationCenter.default, NSApplication.didResignActiveNotification) { _ in
      MainActor.assumeIsolated {
        if self.isLocked { self.reclaimFront("app resigned active") }
      }
    }
    observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification) { _ in
      MainActor.assumeIsolated {
        if self.isLocked { self.buildShields(visible: true) }
        self.runSelfTest { _ in
          // A failed run reports through onSelfTestFailed.
        }
      }
    }
  }

  private func observe(
    _ center: NotificationCenter,
    _ name: Notification.Name,
    using block: @escaping @Sendable (Notification) -> Void
  ) {
    observers.append(center.addObserver(forName: name, object: nil, queue: .main, using: block))
  }

  deinit {
    // Lives as long as the app; nothing to release.
  }
}
