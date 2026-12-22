import AppKit
import OSLog
import PomodoroCore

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
  internal var daemonView = DaemonView()
  private var polling = false
  private var warnings = WarningTracker()
  private let calendar = LocalCalendar()
  private let jira = TaskSource.jira()
  private let todoist = TaskSource.todoist()
  internal private(set) lazy var lock = LockController(calendar: calendar, sources: [jira, todoist])
  internal private(set) lazy var connect = ConnectDialog(jira: jira, todoist: todoist)
  private let warningPanel = WarningPanel()
  private let badge = IntentionBadge()
  private var statusItem: NSStatusItem?
  internal private(set) var selfTestFailures: [SelfTestFailure] = []
  /// When the lock last asked for today's sections; a lift clears it, so the next lock asks at once.
  internal var todayAskedAt: MonotonicInstant?
  /// Whether a Break holds the user now; the Start lock doesn't.
  internal var enforcesBreak: Bool { daemonView.screen(at: clock.now).enforcesBreak }

  internal func applicationDidFinishLaunching(_: Notification) {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    menu.delegate = self
    item.menu = menu
    item.button?.imagePosition = .imageLeading
    statusItem = item

    lock.onEscape = { [weak self] reason in
      // Only a break is enforced; the lock that asks for an intention before auto-start is not.
      guard self?.enforcesBreak == true else {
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
    lock.prompt.onExtendSection = { [weak self] in self?.extend() }
    lock.day.onSave = { [weak self] section in self?.editDay(.saveSection(section)) }
    lock.day.onDelete = { [weak self] clientID in self?.editDay(.deleteSection(clientID: clientID)) }
    lock.onSelfTestFailed = { [weak self] failures in
      self?.selfTestFailures = failures
      self?.log.error("tamper 7, lock check failed: \(failures.description, privacy: .public)")
      self?.report(.selfTestFailed(failures.map(\.description)))
    }
    warningPanel.onStoppingPoint = { [weak self] in self?.send(.done) }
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
    enforcesBreak ? .terminateCancel : .terminateNow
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

  private func answerLock(_ request: DaemonRequest) {
    Task { apply(await daemon.send(request)) }
  }

  internal func send(_ request: DaemonRequest) {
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

  private func apply(_ response: DaemonResponse) {
    daemonView.apply(response, at: clock.now)
    render()
  }

  internal func render() {
    let shown = daemonView.screen(at: clock.now)
    statusItem?.button?.title = shown.menuTitle
    statusItem?.button?.image = MenuGlyphImage.image(for: shown.glyph)
    badge.show(shown.badge?.text, link: shown.badge.flatMap { ticketLink($0.label) })

    if case .lock(let lockScreen) = shown.content {
      warningPanel.hide()
      // An app-modal dialog blocks clicks on the shields, so the intention field and buttons couldn't be reached.
      if NSApp.modalWindow != nil { NSApp.abortModal() }
      showToday(breakLeft: lockScreen.breakLeft)
      lock.show(lockScreen)
      return
    }
    if lock.isLocked { lockLifted() }
    lock.unlock()
    guard case .warning(let remaining, let rules) = shown.content else {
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

  /// An OS update always restarts the Mac and so relaunches the app, so this also covers "after an OS update".
  private func runLaunchSelfTest() {
    lock.runSelfTest { failures in
      if failures.isEmpty { self.selfTestFailures = [] }
    }
  }

  deinit {
    // Lives as long as the app; nothing to release.
  }
}

@MainActor
internal func showRefusal(_ error: DaemonError) {
  let alert = NSAlert()
  alert.messageText = "Pomodoro"
  alert.informativeText = error.description
  NSApp.activate(ignoringOtherApps: true)
  alert.runModal()
}
