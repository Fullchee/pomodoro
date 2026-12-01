import AppKit
import OSLog
import PomodoroCore

/// Menu-bar timer. `pomodorod` owns the timeline; the app polls it and draws the warning and the lock.
@MainActor
internal final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
  // swiftlint:disable:next no_magic_numbers
  internal static let startChoices = [10, 15, 20, 25, 30, 45]  // the menu's section lengths; the list is the constant
  /// Four polls a second; the daemon reads a report older than 5 s as the app gone.
  private static let pollInterval = 0.25

  internal let clock = MachContinuousClock()
  private let log = Logger(subsystem: "local.pomodoro", category: "app")
  private let daemon = DaemonClient(transport: XPCTransport.daemon())
  internal private(set) var status: Status?
  internal private(set) var polledAt = MonotonicInstant(nanoseconds: 0)
  private var polling = false
  internal private(set) var daemonError: DaemonError?
  private var warnings = WarningTracker()
  internal let lock = LockController()
  private let warningPanel = WarningPanel()
  private let calendar = LocalCalendar()
  private var statusItem: NSStatusItem?
  internal private(set) var selfTestFailures: [SelfTestFailure] = []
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
  internal var extendTitle: String? {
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
    lock.extendButtons.onExtend = { [weak self] in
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

  internal func send(_ request: DaemonRequest) {
    Task { answer(await daemon.send(request)) }
  }

  /// On the break lock a refusal alert would sit unseen behind the shield, so there it only logs.
  private func answer(_ response: DaemonResponse) {
    if case .failure(let error) = response {
      if status?.phase == .onBreak {
        log.error("refused on the lock: \(error.description, privacy: .public)")
      } else {
        showRefusal(error)
      }
    }
    apply(response)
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
      lock.extendButtons.show(extendTitle)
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

  @objc
  internal func extend() {
    guard !extendPending else {
      return
    }
    extendPending = true
    render()
    Task {
      let response = await daemon.send(.extend)
      extendPending = false
      answer(response)
    }
  }

  deinit {
    // Lives as long as the app; nothing to release.
  }
}
