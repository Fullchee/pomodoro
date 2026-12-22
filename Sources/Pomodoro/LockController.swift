import AppKit
import PomodoroCore

/// The break lock, built exactly as the `prototype/lock-probe` run proved:
/// one shield-level window per screen, kiosk options, a key event tap and a front check.
@MainActor
internal final class LockController: CheckedLock {
  private static let lineSpacing: CGFloat = 20
  private static let screenUnlockedNotification = Notification.Name("com.apple.screenIsUnlocked")

  /// The lock that shows, or nil when none does.
  private var shown: LockScreen?
  private var windows: [ShieldWindow] = []
  private var lineFields: [[NSTextField]] = []
  private var checkInRows: [NSStackView] = []
  private var lines: [String] = []
  private let tap = KeyTap()
  internal let picker = CheckInPicker()
  /// The review, extend and intention controls; the app sets their handlers.
  internal let prompt = IntentionPrompt()
  /// Holds the Stand-up note; the lock closes it, because only one window can show the note's view.
  internal let standup = StandupPanel(note: StandupNote(file: StandupNote.defaultFile))
  private let agenda: LockAgenda
  private let day: LockDayTimeline
  private let tickets: LockPickList
  private var observers: [any NSObjectProtocol] = []
  internal private(set) lazy var selfTest = SelfTest(lock: self)

  internal var isLocked: Bool { shown != nil }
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

  internal init(calendar: LocalCalendar, sources: [any PickSource], timeline: DayTimeline) {
    agenda = LockAgenda(calendar: calendar)
    day = LockDayTimeline(timeline)
    tickets = LockPickList(sources: sources, defaults: .standard)
    tickets.onPick = { [prompt] intention in prompt.choose(intention) }
    observeFront()
  }

  /// Called every tick while a lock shows.
  internal func show(_ screen: LockScreen) {
    let isStarting = !isLocked
    shown = screen
    update(lines: screen.lines)
    agenda.refresh(now: Date())
    if isStarting {
      startLock()
    } else {
      checkFrontAtTick()
    }
    for row in checkInRows {
      row.isHidden = !screen.checkInDue
    }
    let wasAsking = prompt.isAskingForIntention
    prompt.show(screen)
    tickets.show(prompt.isAskingForIntention)
    if prompt.isAskingForIntention, !wasAsking { focusPrompt() }
  }

  /// Activation is async, so the front check starts on the tick after the lock.
  private func startLock() {
    standup.close()
    NSApp.setActivationPolicy(.regular)
    applyKiosk()
    buildShields(visible: true)
    // The event form shows for the whole break, and the filter still drops every shortcut.
    tap.start(allowsTyping: true)
    selfTest.lockStarted()
    NSApp.activate(ignoringOtherApps: true)
  }

  private func update(lines: [String]) {
    self.lines = lines
    for fields in lineFields {
      for (field, text) in zip(fields, lines + Array(repeating: "", count: max(fields.count - lines.count, 0))) {
        field.stringValue = text
      }
    }
  }

  internal func unlock() {
    guard isLocked else {
      return
    }
    selfTest.lockWillLift()
    shown = nil
    prompt.show(nil)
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
    checkIn.isHidden = shown?.checkInDue != true
    checkInRows.append(checkIn)
    let prompts = withPrompt ? [prompt.reviewRow, prompt.intentionRow, prompt.extendRow, standup.note.view] : []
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
