import AppKit
import OSLog
import PomodoroCore

private let kLabelFieldWidth: CGFloat = 260

/// Menu-bar timer. `pomodorod` owns the timeline; the app polls it and draws the warning and the lock.
@MainActor
internal final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
  /// Four polls a second; the daemon reads a report older than 5 s as the app gone.
  private static let pollInterval = 0.25
  /// Lets macOS batch the poll's wakeups with other timers; a lock up to 50 ms late is unnoticeable.
  private static let pollTolerance = 0.05

  internal let clock = MachContinuousClock()
  internal let log = Logger(subsystem: "local.pomodoro", category: "app")
  internal let daemon = DaemonClient(transport: XPCTransport.daemon())
  internal private(set) var status: Status?
  private var polledAt = MonotonicInstant(nanoseconds: 0)
  private var polling = false
  private var daemonError: DaemonError?
  private var warnings = WarningTracker()
  private let calendar = LocalCalendar()
  private let jira = TaskSource.jira()
  private let todoist = TaskSource.todoist()
  internal private(set) lazy var lock = LockController(calendar: calendar, sources: [jira, todoist])
  private lazy var connect = ConnectDialog(jira: jira, todoist: todoist)
  private let warningPanel = WarningPanel()
  private let badge = IntentionBadge()
  private var statusItem: NSStatusItem?
  private var selfTestFailures: [SelfTestFailure] = []
  /// When the lock last asked for today's sections; a lift clears it, so the next lock asks at once.
  internal var todayAskedAt: MonotonicInstant?

  /// A refused request leaves the daemon reachable; only an unreachable one can't take the intention.
  private var daemonUnreachable: Bool {
    guard case .unreachable = daemonError else {
      return false
    }
    return true
  }

  internal func applicationDidFinishLaunching(_: Notification) {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    menu.delegate = self
    item.menu = menu
    item.button?.imagePosition = .imageLeading
    statusItem = item

    lock.onEscape = { [weak self] reason in
      // Only a break is enforced; the lock that asks for an intention before auto-start is not.
      guard self?.status?.phase == .onBreak else {
        return
      }
      self?.log.warning("tamper 6, lock escaped: \(reason, privacy: .public)")
      self?.report(.lockEscaped(reason: reason))
    }
    // A failed answer (already answered, or the break ended) needs no alert over the lock.
    lock.picker.onPick = { [weak self] score in self?.answerLock(score.map { .checkIn(score: $0) } ?? .skipCheckIn) }
    lock.prompt.onIntention = { [weak self] intention in self?.answerLock(.setIntention(intention)) }
    lock.prompt.onReview = { [weak self] review in self?.answerLock(.review(review)) }
    lock.prompt.onExtend = { [weak self] in self?.answerLock(.extendBreak) }
    lock.day.onSave = { [weak self] section in self?.editDay(.saveSection(section)) }
    lock.day.onDelete = { [weak self] clientID in self?.editDay(.deleteSection(clientID: clientID)) }
    lock.onSelfTestFailed = { [weak self] failures in
      self?.selfTestFailures = failures
      self?.log.error("tamper 7, lock check failed: \(failures.description, privacy: .public)")
      self?.report(.selfTestFailed(failures.map(\.description)))
    }
    setUpStandupPanel()
    runLaunchSelfTest()
    calendar.start()
    jira.start()
    todoist.start()

    let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { _ in
      MainActor.assumeIsolated { self.tick() }
    }
    timer.tolerance = Self.pollTolerance
    RunLoop.main.add(timer, forMode: .common)
    tick()
  }

  /// A break never ends early.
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
    activity.busyEvents = BusyEvent.busy(in: calendar.events)
    Task {
      apply(await daemon.send(.attachApp(activity)))
      polling = false
    }
  }

  private func answerLock(_ request: DaemonRequest) {
    Task { apply(await daemon.send(request)) }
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

    case .ok, .settings, .context, .today:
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
    let badgeText = Display.badgeText(phase: phase, label: status?.section?.label)
    badge.show(badgeText, link: badgeText.flatMap(ticketLink))

    if phase == .onBreak, let section = status?.section, let remaining {
      warningPanel.hide()
      // An app-modal dialog blocks clicks on the shields, so the intention field and buttons couldn't be reached.
      if NSApp.modalWindow != nil { NSApp.abortModal() }
      showToday(breakLeft: remaining)
      lock.lock(
        lines: Display.lockLines(label: section.label, remaining: remaining, holdsForIntention: holdsForIntention)
      )
      lock.showCheckIn(status?.checkInDue ?? false)
      lock.showPrompts(
        review: status?.reviewDue == true ? section.label : nil,
        intentionDue: status?.intentionDue ?? false,
        prefill: status?.nextLabel
      )
      lock.prompt.extendButton.isHidden = false
      return
    }
    if phase == .idle, status?.intentionDue == true, !daemonUnreachable {
      showStartLock()
      return
    }
    if lock.isLocked { lockLifted() }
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

  /// The Jira page for a label that starts with a ticket key, once Jira is connected.
  private func ticketLink(_ label: String) -> URL? {
    guard let config = jira.config, let key = JiraTicket.key(startingLabel: label) else {
      return nil
    }
    return config.browseURL(key: key)
  }

  /// Auto-start waits for an intention, so the lock asks for one; setting it starts the section.
  private func showStartLock() {
    warningPanel.hide()
    if NSApp.modalWindow != nil { NSApp.abortModal() }
    showToday(breakLeft: nil)
    lock.lock(lines: Display.startLockLines)
    lock.showCheckIn(false)
    lock.showPrompts(review: nil, intentionDue: true, prefill: nil)
    lock.prompt.extendButton.isHidden = true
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
    if let line = status.flatMap({ Display.calendarLine($0.calendar) }) {
      menu.addItem(disabled(line))
    }
    // Idle, or an auto-started section a plan may still replace.
    if status?.canStartPlan ?? true { menu.addItem(item("Start…", #selector(start))) }
    switch status?.phase {
    case nil, .idle:
      menu.addItem(item("Set intention for the next session…", #selector(setIntention)))

    case .working, .warning:
      if let section = status?.section, let left = status?.remaining(after: clock.now - polledAt) {
        menu.addItem(disabled("\(section.label): \(Display.clock(left)) left"))
      }
      menu.addItem(item("Change intention…", #selector(setIntention)))
      menu.addItem(item("Done, start break now", #selector(done)))

    case .callHold, .meetingHold:
      if let left = status?.remaining(after: clock.now - polledAt) {
        let held = status?.phase == .meetingHold ? "In a Held meeting" : "In a call"
        menu.addItem(disabled("\(held): the break starts when it ends, or in \(Display.clock(left))"))
      }
      menu.addItem(item("Change intention…", #selector(setIntention)))
      menu.addItem(item("Done, start break now", #selector(done)))

    case .onBreak:
      menu.addItem(disabled("On break"))
    }
    menu.addItem(.separator())
    for failure in selfTestFailures {
      menu.addItem(disabled("Lock check: \(failure)"))
    }
    menu.addItem(lock.standup.menuItem())
    let note = lock.standup.note
    menu.addItem(item("Copy stand-up for Slack", #selector(StandupNote.copyForSlack(_:)), target: note))
    connect.addItems(to: menu)
    menu.addItem(item("Check lock", #selector(checkLock)))
  }

  private func item(_ title: String, _ action: Selector, target: AnyObject? = nil) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
    item.target = target ?? self
    return item
  }

  @objc
  private func start() {
    let asked = askForText("What are you working on?", button: "Start \(Rules.defaultSectionMinutes) min")
    // Every work session needs a label, so a blank answer starts nothing.
    guard let label = asked?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty else {
      return
    }
    send(.plan(.single(label: label)))
  }

  /// Working, it renames the running section; idle, it labels the next one.
  @objc
  private func setIntention() {
    let current = status?.phase == .idle ? "" : status?.section?.label ?? ""
    guard let intention = askForText("What's your intention for this session?", button: "Set", text: current) else {
      return
    }
    send(.setIntention(intention))
  }

  @objc
  private func done() {
    send(.done)
  }

  @objc
  private func checkLock() {
    lock.runSelfTest { failures in
      let alert = NSAlert()
      alert.messageText = failures.isEmpty ? "Lock check passed" : "Lock check failed"
      alert.informativeText = failures.map(\.description).joined(separator: "\n")
      NSApp.activate(ignoringOtherApps: true)
      alert.runModal()
    }
  }

  deinit {
    // Lives as long as the app; nothing to release.
  }
}

@MainActor
private func showRefusal(_ error: DaemonError) {
  let alert = NSAlert()
  alert.messageText = "Pomodoro"
  alert.informativeText = error.description
  NSApp.activate(ignoringOtherApps: true)
  alert.runModal()
}

/// The text typed, or nil on Cancel.
@MainActor
private func askForText(_ question: String, button: String, text: String = "") -> String? {
  let alert = NSAlert()
  alert.messageText = question
  let field = IntentionField(width: kLabelFieldWidth)
  field.stringValue = text
  // NSAlert sizes its accessory view from the frame, so the field shows every line it starts with.
  field.frame.size = NSSize(width: kLabelFieldWidth, height: field.intrinsicContentSize.height)
  alert.accessoryView = field
  alert.addButton(withTitle: button)
  alert.addButton(withTitle: "Cancel")
  NSApp.activate(ignoringOtherApps: true)
  alert.window.initialFirstResponder = field
  return alert.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
}

@MainActor
private func disabled(_ title: String) -> NSMenuItem {
  let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
  item.isEnabled = false
  return item
}
