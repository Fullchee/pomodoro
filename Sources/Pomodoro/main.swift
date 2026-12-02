import AppKit
import EventKit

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

MainActor.assumeIsolated {
  let app = NSApplication.shared
  let controller = AppController()
  app.delegate = controller
  app.setActivationPolicy(.accessory)
  app.run()
}
