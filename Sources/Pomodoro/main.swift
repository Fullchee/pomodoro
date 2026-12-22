import AppKit
import EventKit
import PomodoroCore

// macOS answers for the app's own signature only when LaunchServices starts it, so the install wizard asks this way.
if CommandLine.arguments.contains("--check-accessibility") {
  let granted = AXIsProcessTrusted()
  print(granted ? "granted" : "missing")
  exit(granted ? 0 : 1)
}

// Shows the Calendar prompt if the user has not answered it yet; a past "no" returns at once.
if CommandLine.arguments.contains("--check-calendar") {
  EKEventStore().requestFullAccessToEvents { granted, _ in
    print(granted ? "granted" : "missing")
    exit(granted ? 0 : 1)
  }
  // An unanswered or hidden prompt never calls back, and the wizard waits on this process.
  let promptTimeout: TimeInterval = 120
  DispatchQueue.main.asyncAfter(deadline: .now() + promptTimeout) {
    print("missing")
    exit(1)
  }
  dispatchMain()
}

// Runs the menu's Check lock without an AppController, so a failure here logs no tamper event.
if CommandLine.arguments.contains("--check-lock") {
  MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    // The check draws no Day timeline, so nothing is sent to the daemon.
    let timeline = DayTimeline(daemon: DaemonClient(transport: XPCTransport.daemon()), clock: MachContinuousClock())
    let lock = LockController(calendar: LocalCalendar(store: EventKitCalendarStore()), sources: [], timeline: timeline)
    Task {
      let failures = await lock.selfTest.run().value
      print(failures.isEmpty ? "passed" : failures.map(\.description).joined(separator: "\n"))
      exit(failures.isEmpty ? 0 : 1)
    }
    app.run()
  }
}

/// Exits 0 once the piped config saves and its list loads.
@MainActor
private func connectFromStandardInput<Config>(_ source: TaskSource<Config>) -> Never {
  Task { exit(await source.connectFromStandardInput() ? 0 : 1) }
  dispatchMain()
}

// `just install` pipes each token in here, so it lands in the Keychain under the app's own signature.
if CommandLine.arguments.contains("--connect-jira") {
  MainActor.assumeIsolated { connectFromStandardInput(TaskSource.jira()) }
}
if CommandLine.arguments.contains("--connect-todoist") {
  MainActor.assumeIsolated { connectFromStandardInput(TaskSource.todoist()) }
}

MainActor.assumeIsolated {
  let app = NSApplication.shared
  let controller = AppController()
  app.delegate = controller
  app.setActivationPolicy(.accessory)
  app.run()
}
