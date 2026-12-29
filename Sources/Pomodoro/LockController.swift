import AppKit
import PomodoroCore

/// The break lock, built exactly as the `prototype/lock-probe` run proved:
/// one shield-level window per screen, kiosk options, a key event tap and a front check.
@MainActor
internal final class LockController: CheckedLock {
  private static let screenUnlockedNotification = Notification.Name("com.apple.screenIsUnlocked")

  private var windows: [ShieldWindow] = []
  private let tap = KeyTap()
  private let content: LockContent?
  private var observers: [any NSObjectProtocol] = []
  internal private(set) lazy var selfTest = SelfTest(lock: self)

  internal private(set) var isLocked = false
  internal var screens: [CGRect] { NSScreen.screens.map(\.frame) }
  internal var shields: [CGRect] { windows.filter(\.isVisible).map(\.frame) }
  internal var tapEnabled: Bool { tap.isEnabled }

  /// Tamper trigger 6.
  ///
  /// M4 sends these to the daemon's tamper log.
  internal var onEscape: (String) -> Void = { _ in
    // Escapes before the app sets a handler go unreported.
  }

  /// Whether a Break holds the user at this moment, read at each front event.
  internal var enforcesBreak: () -> Bool = { false }

  /// `content` is nil for a controller that only runs the Self-test, whose shields are invisible.
  internal init(content: LockContent?) {
    self.content = content
    observeFront()
  }

  /// Called every tick while a lock shows.
  internal func show(_ screen: LockScreen) {
    let wasTyping = content?.typingView != nil
    content?.show(screen)
    if isLocked {
      checkFrontAtTick()
    } else {
      isLocked = true
      startLock()
    }
    if !wasTyping, content?.typingView != nil { focusPrompt() }
  }

  /// Activation is async, so the front check starts on the tick after the lock.
  private func startLock() {
    NSApp.setActivationPolicy(.regular)
    applyKiosk()
    buildShields(visible: true)
    // Every phase of a break can show something to type in, and the filter still drops every shortcut.
    tap.start(allowsTyping: true)
    selfTest.lockStarted()
    NSApp.activate(ignoringOtherApps: true)
  }

  internal func unlock() {
    guard isLocked else {
      return
    }
    selfTest.lockWillLift()
    isLocked = false
    content?.show(nil)
    tap.stop()
    removeShields()
    NSApp.presentationOptions = []
    NSApp.setActivationPolicy(.accessory)
  }

  internal func raiseTestShields() {
    buildShields(visible: false)
    tap.start(allowsTyping: false)
  }

  internal func removeTestShields() {
    tap.stop()
    removeShields()
  }

  /// Catches a lost front that no notification reported.
  private func checkFrontAtTick() {
    if !NSApp.isActive {
      checkFront(.inactiveAtTick(frontmost: NSWorkspace.shared.frontmostApplication?.bundleIdentifier))
    }
  }

  private func checkFront(_ event: FrontEvent) {
    let check = FrontCheck(
      event,
      lockShows: isLocked,
      enforcesBreak: enforcesBreak(),
      sessionLocked: ScreenLock.sessionIsLocked()
    )
    if let reason = check.escape { onEscape(reason) }
    if check.takesFrontBack { takeFront() }
  }

  private func applyKiosk() {
    NSApp.presentationOptions = [
      .hideDock, .hideMenuBar, .disableProcessSwitching, .disableForceQuit,
      .disableSessionTermination, .disableAppleMenu, .disableHideApplication,
    ]
  }

  private func takeFront() {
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
    if let view = content?.typingView { window.makeFirstResponder(view) }
  }

  private func buildShields(visible: Bool) {
    removeShields()
    windows = NSScreen.screens.map { screen in
      let window = ShieldWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
      window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
      window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
      window.backgroundColor = ShieldWindow.color
      window.isReleasedWhenClosed = false
      window.setFrame(screen.frame, display: false)
      return window
    }
    guard visible else {
      for window in windows {
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderFrontRegardless()
      }
      return
    }
    content?.fill(windows.compactMap(\.contentView))
    for window in windows {
      window.makeKeyAndOrderFront(nil)
    }
    focusPrompt()
  }

  private func removeShields() {
    for window in windows {
      window.orderOut(nil)
    }
    windows = []
    content?.fill([])
  }

  private func observeFront() {
    let workspace = NSWorkspace.shared.notificationCenter
    observe(workspace, NSWorkspace.didActivateApplicationNotification) { note in
      let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
      let event = FrontEvent.appActivated(
        bundleID: app?.bundleIdentifier,
        isPomodoro: app?.processIdentifier == getpid()
      )
      MainActor.assumeIsolated { self.checkFront(event) }
    }
    observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { _ in
      MainActor.assumeIsolated { self.checkFront(.sessionResigned) }
    }
    observe(NotificationCenter.default, NSApplication.didResignActiveNotification) { _ in
      MainActor.assumeIsolated {
        self.checkFront(.resignedActive(frontmost: NSWorkspace.shared.frontmostApplication?.bundleIdentifier))
      }
    }
    observe(DistributedNotificationCenter.default(), Self.screenUnlockedNotification) { _ in
      MainActor.assumeIsolated { self.checkFront(.screenUnlocked) }
    }
    observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification) { _ in
      MainActor.assumeIsolated {
        if self.isLocked { self.buildShields(visible: true) }
        self.selfTest.run()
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
