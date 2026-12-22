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

  private let clock = MachContinuousClock()
  internal let log = Logger(subsystem: "local.pomodoro", category: "app")
  private let daemon = DaemonClient(transport: XPCTransport.daemon())
  internal private(set) lazy var link = DaemonLink(daemon: daemon, clock: clock)
  private var warnings = WarningTracker()
  private let calendar = LocalCalendar(store: EventKitCalendarStore())
  private let jira = TaskSource.jira()
  private let todoist = TaskSource.todoist()
  private lazy var dayTimeline = DayTimeline(daemon: daemon, clock: clock)
  internal private(set) lazy var lock = LockController(
    calendar: calendar,
    sources: [jira, todoist],
    timeline: dayTimeline
  )
  internal private(set) lazy var connect = ConnectDialog(jira: jira, todoist: todoist)
  private let warningPanel = WarningPanel()
  private let badge = IntentionBadge()
  private var statusItem: NSStatusItem?
  internal private(set) var selfTestFailures: [SelfTestFailure] = []

  internal func applicationDidFinishLaunching(_: Notification) {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    menu.delegate = self
    item.menu = menu
    item.button?.imagePosition = .imageLeading
    statusItem = item

    link.onChange = { [weak self] in self?.render() }
    link.onRefusal = { error in showRefusal(error) }
    link.onLog = { [weak self] line in self?.log.error("\(line, privacy: .public)") }
    lock.onEscape = { [weak self] reason in
      // Only a break is enforced; the lock that asks for an intention before auto-start is not.
      guard self?.link.screen.enforcesBreak == true else {
        return
      }
      self?.log.warning("tamper 6, lock escaped: \(reason, privacy: .public)")
      self?.link.report(.lockEscaped(reason: reason))
    }
    lock.picker.onPick = { [weak self] score in self?.link.send(score.map { .checkIn(score: $0) } ?? .skipCheckIn) }
    lock.prompt.onIntention = { [weak self] intention in self?.link.send(.setIntention(intention)) }
    lock.prompt.onReview = { [weak self] review in self?.link.send(.review(review)) }
    lock.prompt.onExtend = { [weak self] in self?.link.send(.extendBreak) }
    lock.prompt.onExtendSection = { [weak self] in self?.link.extend() }
    lock.onSelfTestFailed = { [weak self] failures in
      self?.selfTestFailures = failures
      self?.log.error("tamper 7, lock check failed: \(failures.description, privacy: .public)")
      self?.link.report(.selfTestFailed(failures.map(\.description)))
    }
    warningPanel.onStoppingPoint = { [weak self] in self?.link.send(.done) }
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
    link.screen.enforcesBreak ? .terminateCancel : .terminateNow
  }

  private func tick() {
    render()
    var activity = SystemActivity.read()
    activity.busy = calendar.busyTimes(at: Date())
    link.poll(activity)
  }

  private func render() {
    let shown = link.screen
    statusItem?.button?.title = shown.menuTitle
    statusItem?.button?.image = MenuGlyphImage.image(for: shown.glyph)
    badge.show(shown.badge?.text, link: shown.badge.flatMap { ticketLink($0.label) })

    if case .lock(let lockScreen) = shown.content {
      warningPanel.hide()
      // An app-modal dialog blocks clicks on the shields, so the intention field and buttons couldn't be reached.
      if NSApp.modalWindow != nil { NSApp.abortModal() }
      let now = Date()
      dayTimeline.show(upcoming: link.upcoming(at: now), at: now)
      lock.show(lockScreen)
      return
    }
    if lock.isLocked {
      dayTimeline.reset()
      sendStandupNote()
    }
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
private func showRefusal(_ error: DaemonError) {
  let alert = NSAlert()
  alert.messageText = "Pomodoro"
  alert.informativeText = error.description
  NSApp.activate(ignoringOtherApps: true)
  alert.runModal()
}
