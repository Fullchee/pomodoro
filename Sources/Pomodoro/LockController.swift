import AppKit
import PomodoroCore

/// Borderless window that can take key focus, so keystrokes never fall through to another app.
final class ShieldWindow: NSWindow {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { true }
}

/// The break lock, built exactly as the `prototype/lock-probe` run proved:
/// one shield-level window per screen, kiosk options, a key event tap and a front check.
@MainActor
final class LockController {
  private(set) var isLocked = false
  private var windows: [ShieldWindow] = []
  private var lineFields: [[NSTextField]] = []
  private var checkInRows: [NSStackView] = []
  private var lines: [String] = []
  private var checkInShown = false
  private let tap = KeyTap()
  private let picker = CheckInPicker()
  private var selfTestRun = 0
  private var selfTestCompletions: [@MainActor ([SelfTestFailure]) -> Void] = []

  /// Tamper trigger 6. M4 sends these to the daemon's tamper log.
  var onEscape: (String) -> Void = { _ in }
  /// Tamper trigger 7.
  var onSelfTestFailed: ([SelfTestFailure]) -> Void = { _ in }
  /// A Storm to Sun score, or nil for Skip.
  var onCheckIn: (Int?) -> Void {
    get { picker.onPick }
    set { picker.onPick = newValue }
  }

  init() {
    observeEscapes()
  }

  /// Called every tick during a break. Activation is async, so the front check starts on the tick after the lock.
  func lock(lines: [String]) {
    self.lines = lines
    guard !isLocked else {
      update(lines: lines)
      return checkFront()
    }
    isLocked = true
    NSApp.setActivationPolicy(.regular)
    applyKiosk()
    buildShields(visible: true)
    if !tap.start() { onSelfTestFailed([.tapOff]) }
    NSApp.activate(ignoringOtherApps: true)
  }

  func update(lines: [String]) {
    self.lines = lines
    for fields in lineFields {
      for (field, text) in zip(fields, lines + Array(repeating: "", count: max(fields.count - lines.count, 0))) {
        field.stringValue = text
      }
    }
  }

  /// Shows the Check-in picker on every screen while one is due.
  func showCheckIn(_ due: Bool) {
    checkInShown = due
    checkInRows.forEach { $0.isHidden = !due }
  }

  func unlock() {
    guard isLocked else { return }
    isLocked = false
    tap.stop()
    removeShields()
    NSApp.presentationOptions = []
    NSApp.setActivationPolicy(.accessory)
  }

  /// Catches a lost front that no notification reported.
  private func checkFront() {
    if !NSApp.isActive { reclaimFront("app inactive at tick") }
  }

  /// Shows a 1-second invisible lock and checks every screen is covered and the tap is on.
  /// A newer run replaces the shields of one in flight, so only the newest run checks and reports to every caller.
  func runSelfTest(completion: @escaping @MainActor ([SelfTestFailure]) -> Void = { _ in }) {
    selfTestCompletions.append(completion)
    guard !isLocked else {
      return finishSelfTest()
    }
    buildShields(visible: false)
    tap.start()
    selfTestRun += 1
    let run = selfTestRun
    Task { @MainActor in
      try? await Task.sleep(for: .seconds(1))
      guard run == self.selfTestRun else { return }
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
      tapEnabled: tap.isEnabled)
    if !failures.isEmpty { onSelfTestFailed(failures) }
    let completions = selfTestCompletions
    selfTestCompletions = []
    completions.forEach { $0(failures) }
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
    windows.forEach { $0.makeKeyAndOrderFront(nil) }
    applyKiosk()
  }

  private func buildShields(visible: Bool) {
    removeShields()
    for screen in NSScreen.screens {
      let window = ShieldWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
      window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
      window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
      window.backgroundColor = NSColor(calibratedRed: 0.08, green: 0.1, blue: 0.14, alpha: 1)
      window.isReleasedWhenClosed = false
      if visible {
        lineFields.append(addLines(to: window))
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
  }

  private func removeShields() {
    windows.forEach { $0.orderOut(nil) }
    windows = []
    lineFields = []
    checkInRows = []
  }

  private func addLines(to window: NSWindow) -> [NSTextField] {
    let sizes: [CGFloat] = [28, 96, 24, 20]
    let fields = sizes.map { size in
      let field = NSTextField(labelWithString: "")
      field.font = .systemFont(ofSize: size, weight: size > 90 ? .light : .semibold)
      field.textColor = .white
      // Selectable text opens Look Up, which activates another app.
      field.isSelectable = false
      field.alignment = .center
      return field
    }
    let checkIn = picker.makeRow()
    checkIn.isHidden = !checkInShown
    checkInRows.append(checkIn)
    let stack = NSStackView(views: fields + [checkIn])
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = 20
    stack.translatesAutoresizingMaskIntoConstraints = false
    let content = window.contentView!
    content.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.centerXAnchor.constraint(equalTo: content.centerXAnchor),
      stack.centerYAnchor.constraint(equalTo: content.centerYAnchor),
    ])
    return fields
  }

  private func observeEscapes() {
    let workspace = NSWorkspace.shared.notificationCenter
    workspace.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) {
      note in
      let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
      let name = app?.bundleIdentifier ?? "unknown app"
      let pid = app?.processIdentifier
      MainActor.assumeIsolated {
        guard self.isLocked, pid != getpid() else { return }
        self.reclaimFront("app activated: \(name)")
      }
    }
    workspace.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) {
      _ in
      MainActor.assumeIsolated {
        if self.isLocked { self.onEscape("session resigned: user switch or login window") }
      }
    }
    NotificationCenter.default.addObserver(
      forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
    ) { _ in
      MainActor.assumeIsolated {
        if self.isLocked { self.reclaimFront("app resigned active") }
      }
    }
    NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
    ) { _ in
      MainActor.assumeIsolated {
        if self.isLocked { self.buildShields(visible: true) }
        self.runSelfTest()
      }
    }
  }
}
