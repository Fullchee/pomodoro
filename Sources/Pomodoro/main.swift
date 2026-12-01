import AppKit

// macOS answers for the app's own signature only when LaunchServices starts it, so the install wizard asks this way.
if CommandLine.arguments.contains("--check-accessibility") {
  let granted = AXIsProcessTrusted()
  print(granted ? "granted" : "missing")
  exit(granted ? 0 : 1)
}

MainActor.assumeIsolated {
  let app = NSApplication.shared
  let controller = AppController()
  app.delegate = controller
  app.setActivationPolicy(.accessory)
  app.run()
}
