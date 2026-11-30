import AppKit
import OSLog
import PomodoroCore

/// Menu-bar timer. Owns the timeline in M1; M2 moves the timeline to the daemon.
@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private static let startChoices = [10, 15, 20, 25, 30, 45]

  private let clock = MachContinuousClock()
  private let log = Logger(subsystem: "local.pomodoro", category: "app")
  private var timeline = Timeline()
  private var warnings = WarningTracker()
  private let lock = LockController()
  private let warningPanel = WarningPanel()
  private var statusItem: NSStatusItem!
  private var sleptAt: MonotonicInstant?
  private var selfTestFailures: [SelfTestFailure] = []

  func applicationDidFinishLaunching(_ notification: Notification) {
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    menu.delegate = self
    statusItem.menu = menu

    lock.onEscape = { [log] reason in log.warning("tamper 6, lock escaped: \(reason, privacy: .public)") }
    lock.onSelfTestFailed = { [weak self] failures in
      self?.selfTestFailures = failures
      self?.log.error("tamper 7, self-test failed: \(failures.description, privacy: .public)")
    }
    observeSleep()
    runLaunchSelfTest()

    let timer = Timer(timeInterval: 0.25, repeats: true) { _ in
      MainActor.assumeIsolated { self.tick() }
    }
    RunLoop.main.add(timer, forMode: .common)
    tick()
  }

  /// A break never ends early. Outside a break, logout and restart must still work.
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    timeline.phase(at: clock.now) == .onBreak ? .terminateCancel : .terminateNow
  }

  private func tick() {
    // A tick that beats didWake would replay the sleep as working time and lose the rested outcome.
    if sleptAt == nil { record(timeline.advance(to: clock.now)) }
    render()
  }

  private func record(_ events: [TimelineEvent]) {
    for event in events {
      log.info("\(String(describing: event), privacy: .public)")
      if case .sectionStarted = event { warnings.reset() }
    }
  }

  private func render() {
    let now = clock.now
    let phase = timeline.phase(at: now)
    let remaining = timeline.remaining(at: now)
    statusItem.button?.title = Display.menuTitle(phase: phase, remaining: remaining)

    if case .onBreak(let rest) = timeline.state, let remaining {
      warningPanel.hide()
      lock.lock(lines: Display.lockLines(for: rest, remaining: remaining))
      return
    }
    lock.unlock()
    guard phase == .warning, let remaining else { return warningPanel.hide() }
    if warnings.update(remaining: remaining, rules: timeline.rules) == .urgent { NSSound.beep() }
    warningPanel.show(warnings.fired, remaining: remaining)
  }

  private func observeSleep() {
    let workspace = NSWorkspace.shared.notificationCenter
    workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
      MainActor.assumeIsolated { self.sleptAt = self.clock.now }
    }
    workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
      MainActor.assumeIsolated {
        guard let asleep = self.sleptAt else { return }
        self.sleptAt = nil
        self.record(self.timeline.systemSlept(from: asleep, to: self.clock.now))
        self.render()
      }
    }
  }

  /// An OS update always restarts the Mac and so relaunches the app, so this also covers "after an OS update".
  private func runLaunchSelfTest() {
    lock.runSelfTest { failures in
      if failures.isEmpty { self.selfTestFailures = [] }
    }
  }

  // MARK: Menu

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    let now = clock.now
    switch timeline.state {
    case .idle:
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
    case .working(let active):
      menu.addItem(disabled("\(active.section.label): \(Display.clock(timeline.remaining(at: now) ?? .zero)) left"))
      menu.addItem(item("Done, start break now", #selector(done)))
    case .onBreak:
      menu.addItem(disabled("On break"))
    }
    menu.addItem(.separator())
    for failure in selfTestFailures {
      menu.addItem(disabled("Self-test: \(failure)"))
    }
    menu.addItem(item("Run self-test", #selector(selfTest)))
    if timeline.state == .idle {
      menu.addItem(item("Quit", #selector(NSApplication.terminate(_:)), target: NSApp))
    }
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

  @objc private func startDefault() {
    start(.single())
  }

  @objc private func startMinutes(_ sender: NSMenuItem) {
    start(.single(minutes: sender.tag))
  }

  @objc private func startWithLabel() {
    let alert = NSAlert()
    alert.messageText = "What are you working on?"
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
    alert.accessoryView = field
    alert.addButton(withTitle: "Start \(Rules.defaultSectionMinutes) min")
    alert.addButton(withTitle: "Cancel")
    NSApp.activate(ignoringOtherApps: true)
    alert.window.initialFirstResponder = field
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    start(.single(label: field.stringValue))
  }

  private func start(_ plan: Plan) {
    do {
      record(try timeline.start(plan, at: clock.now))
    } catch {
      log.error("start refused: \(String(describing: error), privacy: .public)")
    }
    render()
  }

  @objc private func done() {
    record((try? timeline.finishSection(at: clock.now)) ?? [])
    render()
  }

  @objc private func selfTest() {
    lock.runSelfTest { failures in
      let alert = NSAlert()
      alert.messageText = failures.isEmpty ? "Self-test passed" : "Self-test failed"
      alert.informativeText = failures.map(\.description).joined(separator: "\n")
      NSApp.activate(ignoringOtherApps: true)
      alert.runModal()
    }
  }
}
