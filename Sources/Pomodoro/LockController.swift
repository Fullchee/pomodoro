import AppKit
import PomodoroCore

/// The break lock, built exactly as the `prototype/lock-probe` run proved:
/// one shield-level window per screen, kiosk options, a key event tap and a front check.
@MainActor
internal final class LockController {
  private static let lineSpacing: CGFloat = 20
  private static let screenUnlockedNotification = Notification.Name("com.apple.screenIsUnlocked")

  internal private(set) var isLocked = false
  private var windows: [ShieldWindow] = []
  private var lineFields: [[NSTextField]] = []
  private var checkInRows: [NSStackView] = []
  private var lines: [String] = []
  private var checkInShown = false
  private let tap = KeyTap()
  internal let picker = CheckInPicker()
  /// The review, extend and intention controls; the app sets their handlers.
  internal let prompt = IntentionPrompt()
  /// Holds the Stand-up note; the lock closes it, because only one window can show the note's view.
  internal let standup = StandupPanel(note: StandupNote(file: StandupNote.defaultFile))
  private let agenda: LockAgenda
  /// The app fills in its sections and upcoming block.
  internal let day = LockDayTimeline()
  private let tickets: LockPickList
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

  internal init(calendar: LocalCalendar, sources: [any PickSource]) {
    agenda = LockAgenda(calendar: calendar)
    tickets = LockPickList(sources: sources, defaults: .standard)
    tickets.onPick = { [prompt] intention in prompt.choose(intention) }
    observeEscapes()
  }

  /// Called every tick during a break.
  ///
  /// Activation is async, so the front check starts on the tick after the lock.
  internal func lock(lines: [String]) {
    update(lines: lines)
    agenda.refresh(now: Date())
    day.refresh(now: Date())
    tickets.refresh()
    guard !isLocked else {
      checkFront()
      return
    }
    isLocked = true
    standup.close()
    NSApp.setActivationPolicy(.regular)
    applyKiosk()
    buildShields(visible: true)
    // The event form shows for the whole break, and the filter still drops every shortcut.
    if !tap.start(allowsTyping: true) { onSelfTestFailed([.tapOff]) }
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

  /// `review` is the section to ask "Did you do it?" about, or nil once answered.
  internal func showPrompts(review: String?, intentionDue: Bool, prefill: String?) {
    let wasAsking = prompt.isAskingForIntention
    prompt.show(review: review, intentionDue: intentionDue, prefill: prefill)
    tickets.show(prompt.isAskingForIntention)
    if prompt.isAskingForIntention, !wasAsking { focusPrompt() }
  }

  internal func unlock() {
    guard isLocked else {
      return
    }
    isLocked = false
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
    tap.start(allowsTyping: false)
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
    if !NSApp.isActive {
      reclaimFront("app inactive at tick", from: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
    }
  }

  private func applyKiosk() {
    NSApp.presentationOptions = [
      .hideDock, .hideMenuBar, .disableProcessSwitching, .disableForceQuit,
      .disableSessionTermination, .disableAppleMenu, .disableHideApplication,
    ]
  }

  /// The lock screen keeps the front while the session is locked; the unlock observer takes it back.
  ///
  /// A loginwindow dialog on an unlocked screen is no escape, but the front still comes back.
  private func reclaimFront(_ reason: String, from frontmost: String?) {
    let sessionLocked = ScreenLock.sessionIsLocked()
    if !ScreenLock.tookFront(frontmost: frontmost, sessionLocked: sessionLocked) {
      onEscape(reason)
    }
    guard !sessionLocked else {
      return
    }
    takeFront()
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
    if prompt.isAskingForIntention { window.makeFirstResponder(prompt.field) }
  }

  private func buildShields(visible: Bool) {
    removeShields()
    for screen in NSScreen.screens {
      let window = ShieldWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
      window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
      window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
      window.backgroundColor = ShieldWindow.color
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
  }

  private func addLines(to window: NSWindow, withPrompt: Bool) -> [NSTextField] {
    let fields = ShieldLines.makeFields()
    let checkIn = picker.makeRow()
    checkIn.isHidden = !checkInShown
    checkInRows.append(checkIn)
    let prompts = withPrompt ? [prompt.reviewRow, prompt.intentionRow, prompt.extendButton, standup.note.view] : []
    let stack = NSStackView(views: fields + [checkIn] + prompts)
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
    if withPrompt {
      agenda.attach(to: content, above: day.view)
      tickets.attach(to: content)
    }
    return fields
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
        self.reclaimFront("app activated: \(name)", from: app?.bundleIdentifier)
      }
    }
    observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { _ in
      MainActor.assumeIsolated {
        if self.isLocked { self.onEscape("session resigned: user switch or login window") }
      }
    }
    observe(NotificationCenter.default, NSApplication.didResignActiveNotification) { _ in
      MainActor.assumeIsolated {
        if self.isLocked {
          self.reclaimFront("app resigned active", from: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        }
      }
    }
    observe(DistributedNotificationCenter.default(), Self.screenUnlockedNotification) { _ in
      MainActor.assumeIsolated {
        if self.isLocked { self.takeFront() }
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
