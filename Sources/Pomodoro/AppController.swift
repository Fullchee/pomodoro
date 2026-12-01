import AppKit
import OSLog
import PomodoroCore

private let kLabelFieldWidth: CGFloat = 260

private let kLabelFieldHeight: CGFloat = 24

/// Menu-bar timer. `pomodorod` owns the timeline; the app polls it and draws the warning and the lock.
@MainActor
internal final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
  // swiftlint:disable:next no_magic_numbers
  private static let startChoices = [10, 15, 20, 25, 30, 45]  // the menu's section lengths; the list is the constant
  /// Four polls a second; the daemon reads a report older than 5 s as the app gone.
  private static let pollInterval = 0.25

  private let clock = MachContinuousClock()
  private let log = Logger(subsystem: "local.pomodoro", category: "app")
  private let daemon = DaemonClient(transport: XPCTransport.daemon())
  private var status: Status?
  private var polledAt = MonotonicInstant(nanoseconds: 0)
  private var polling = false
  private var daemonError: DaemonError?
  private var warnings = WarningTracker()
  private let lock = LockController()
  private let warningPanel = WarningPanel()
  private let calendar = LocalCalendar()
  private var statusItem: NSStatusItem?
  private var selfTestFailures: [SelfTestFailure] = []
  /// A poll answered before the extension still shows the old break, so a second click would spend another one.
  private var extendPending = false

  /// A refused request leaves the daemon reachable; only an unreachable one can't take the intention.
  private var daemonUnreachable: Bool {
    guard case .unreachable = daemonError else {
      return false
    }
    return true
  }

  /// nil when the daemon would refuse an extension now.
  private var extendTitle: String? {
    guard !extendPending, let status, status.canExtend else {
      return nil
    }
    return Display.extendTitle(left: status.extensionsLeft)
  }

  internal func applicationDidFinishLaunching(_: Notification) {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    menu.delegate = self
    item.menu = menu
    item.button?.imagePosition = .imageLeading
    statusItem = item

    lock.onEscape = { [weak self] reason in
      self?.log.warning("tamper 6, lock escaped: \(reason, privacy: .public)")
      self?.report(.lockEscaped(reason: reason))
    }
    // A failed answer (already answered, or the break ended) needs no alert over the lock.
    lock.onCheckIn = { [weak self] score in
      guard let self else {
        return
      }
      Task { self.apply(await self.daemon.send(score.map { .checkIn(score: $0) } ?? .skipCheckIn)) }
    }
    lock.onIntention = { [weak self] intention in
      guard let self else {
        return
      }
      Task { self.apply(await self.daemon.send(.setIntention(intention))) }
    }
    lock.onReview = { [weak self] review in
      guard let self else {
        return
      }
      Task { self.apply(await self.daemon.send(.review(review))) }
    }
    lock.onExtend = { [weak self] in
      self?.extend()
    }
    lock.onSelfTestFailed = { [weak self] failures in
      self?.selfTestFailures = failures
      self?.log.error("tamper 7, self-test failed: \(failures.description, privacy: .public)")
      self?.report(.selfTestFailed(failures.map(\.description)))
    }
    runLaunchSelfTest()
    calendar.start()

    let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { _ in
      MainActor.assumeIsolated { self.tick() }
    }
    RunLoop.main.add(timer, forMode: .common)
    tick()
  }

  /// Only an extension ends a break early, never quitting.
  ///
  /// Outside a break, logout and restart must still work.
  internal func applicationShouldTerminate(_: NSApplication) -> NSApplication.TerminateReply {
    status?.phase == .onBreak ? .terminateCancel : .terminateNow
  }

  /// The poll is `attachApp`, so a daemon restart re-learns which connection is the lock app.
  ///
  /// It carries idle time, the call reading and the Mac's Calendar, which the root daemon can't read outside the login
  /// session.
  private func tick() {
    render()
    guard !polling else {
      return
    }
    polling = true
    var activity = SystemActivity.read()
    activity.busy = calendar.busyTimes(at: Date())
    Task {
      apply(await daemon.send(.attachApp(activity)))
      polling = false
    }
  }

  private func send(_ request: DaemonRequest) {
    Task {
      let response = await daemon.send(request)
      if case .failure(let error) = response { showRefusal(error) }
      apply(response)
    }
  }

  /// Reports fire during a lock, where a refusal alert would sit unseen behind the shield, so failures only log.
  private func report(_ report: AppReport) {
    Task {
      if case .failure(let error) = await daemon.send(.report(report)) {
        log.error("report not delivered: \(error.description, privacy: .public)")
      }
    }
  }

  /// Keeps the last status when the daemon is unreachable, so the lock stays up until the break's own end.
  private func apply(_ response: DaemonResponse) {
    switch response {
    case .status(let fresh):
      status = fresh
      polledAt = clock.now
      daemonError = nil

    case .failure(let error):
      daemonError = error

    case .ok, .settings, .context:
      return
    }
    render()
  }

  /// Once the break's time is up, the lock holds for an intention, but only while the daemon can take one.
  private func render() {
    let remaining = status?.remaining(after: clock.now - polledAt)
    let holdsForIntention =
      remaining.map { status?.holdsForIntention(remaining: $0) == true } == true
      && !daemonUnreachable
    let phase = remaining == .zero && !holdsForIntention ? .idle : status?.phase ?? .idle
    statusItem?.button?.title = Display.menuTitle(phase: phase, remaining: phase == .idle ? nil : remaining)
    statusItem?.button?.image = MenuGlyphImage.image(for: MenuGlyph(phase: phase))

    if phase == .onBreak, let section = status?.section, let remaining {
      warningPanel.hide()
      // An app-modal dialog blocks clicks on the shields, so the intention field and buttons couldn't be reached.
      if NSApp.modalWindow != nil { NSApp.abortModal() }
      lock.lock(
        lines: Display.lockLines(
          label: section.label, outcome: section.outcome, remaining: remaining, holdsForIntention: holdsForIntention
        )
      )
      lock.showCheckIn(status?.checkInDue ?? false)
      lock.showPrompts(
        review: status?.reviewDue == true ? section.label : nil,
        intentionDue: status?.intentionDue ?? false,
        prefill: status?.nextLabel
      )
      lock.showExtend(extendTitle)
      return
    }
    lock.unlock()
    guard phase == .warning, let remaining, let rules = status?.rules else {
      // Every section follows idle or a break, so this resets the warnings once per section.
      warnings.reset()
      warningPanel.hide()
      return
    }
    if warnings.update(remaining: remaining, rules: rules) == .urgent { NSSound.beep() }
    warningPanel.show(warnings.fired, remaining: remaining)
  }

  private func showRefusal(_ error: DaemonError) {
    let alert = NSAlert()
    alert.messageText = "Pomodoro"
    alert.informativeText = error.description
    NSApp.activate(ignoringOtherApps: true)
    alert.runModal()
  }

  /// An OS update always restarts the Mac and so relaunches the app, so this also covers "after an OS update".
  private func runLaunchSelfTest() {
    lock.runSelfTest { failures in
      if failures.isEmpty { self.selfTestFailures = [] }
    }
  }

  // MARK: Menu

  internal func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    if let daemonError {
      menu.addItem(disabled(daemonError.description))
    }
    if status?.canStartPlan ?? true { addStartItems(to: menu) }
    switch status?.phase {
    case nil, .idle:
      menu.addItem(item("Set intention for the next session…", #selector(setIntention)))

    case .working, .warning:
      if let section = status?.section, let left = status?.remaining(after: clock.now - polledAt) {
        menu.addItem(disabled("\(section.label): \(Display.clock(left)) left"))
      }
      menu.addItem(item("Change intention…", #selector(setIntention)))
      menu.addItem(item("Done, start break now", #selector(done)))

    case .callHold:
      if let left = status?.remaining(after: clock.now - polledAt) {
        menu.addItem(disabled("In a call: the break starts when it ends, or in \(Display.clock(left))"))
      }
      menu.addItem(item("Change intention…", #selector(setIntention)))
      menu.addItem(item("Done, start break now", #selector(done)))

    case .onBreak:
      menu.addItem(disabled("On break"))
    }
    addExtras(to: menu)
    menu.addItem(.separator())
    for failure in selfTestFailures {
      menu.addItem(disabled("Self-test: \(failure)"))
    }
    menu.addItem(item("Run self-test", #selector(selfTest)))
  }

  private func addExtras(to menu: NSMenu) {
    if let extendTitle {
      menu.addItem(item(extendTitle, #selector(extend)))
    }
    if let penalty = status?.penaltyMinutes, penalty > 0 {
      menu.addItem(disabled("Tamper penalty: next break +\(penalty) min"))
    }
  }

  /// Idle, or an auto-started section a plan may still replace.
  private func addStartItems(to menu: NSMenu) {
    menu.addItem(item("Start \(Rules.defaultSectionMinutes) min", #selector(startDefault)))
    let more = NSMenuItem(title: "Start for", action: nil, keyEquivalent: "")
    let choices = NSMenu()
    for minutes in Self.startChoices {
      let choice = item("\(minutes) min", #selector(startMinutes(_:)))
      choice.tag = minutes
      choices.addItem(choice)
    }
    more.submenu = choices
    menu.addItem(more)
    menu.addItem(item("Start with label…", #selector(startWithLabel)))
  }

  private func item(_ title: String, _ action: Selector, target: AnyObject? = nil) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
    item.target = target ?? self
    return item
  }

  private func disabled(_ title: String) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    item.isEnabled = false
    return item
  }

  @objc
  private func startDefault() {
    start(.single())
  }

  @objc
  private func startMinutes(_ sender: NSMenuItem) {
    start(.single(minutes: sender.tag))
  }

  @objc
  private func startWithLabel() {
    guard let label = askForText("What are you working on?", button: "Start \(Rules.defaultSectionMinutes) min") else {
      return
    }
    start(.single(label: label))
  }

  /// Working, it renames the running section; idle, it labels the next one.
  @objc
  private func setIntention() {
    let label = status?.phase == .idle ? nil : status?.section?.label
    let current = label == Plan.untitled ? "" : label ?? ""
    guard let intention = askForText("What's your intention for this session?", button: "Set", text: current) else {
      return
    }
    send(.setIntention(intention))
  }

  private func start(_ plan: Plan) {
    send(.plan(plan))
  }

  @objc
  private func done() {
    send(.done)
  }

  @objc
  private func extend() {
    guard !extendPending else {
      return
    }
    extendPending = true
    render()
    Task {
      let response = await daemon.send(.extend)
      extendPending = false
      if case .failure(let error) = response { showRefusal(error) }
      apply(response)
    }
  }

  @objc
  private func selfTest() {
    lock.runSelfTest { failures in
      let alert = NSAlert()
      alert.messageText = failures.isEmpty ? "Self-test passed" : "Self-test failed"
      alert.informativeText = failures.map(\.description).joined(separator: "\n")
      NSApp.activate(ignoringOtherApps: true)
      alert.runModal()
    }
  }

  deinit {
    // Lives as long as the app; nothing to release.
  }
}

/// The text typed, or nil on Cancel.
@MainActor
private func askForText(_ question: String, button: String, text: String = "") -> String? {
  let alert = NSAlert()
  alert.messageText = question
  let field = NSTextField(frame: NSRect(x: 0, y: 0, width: kLabelFieldWidth, height: kLabelFieldHeight))
  field.stringValue = text
  alert.accessoryView = field
  alert.addButton(withTitle: button)
  alert.addButton(withTitle: "Cancel")
  NSApp.activate(ignoringOtherApps: true)
  alert.window.initialFirstResponder = field
  return alert.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
}
