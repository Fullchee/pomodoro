import Foundation
import OSLog
import PomodoroCore

/// `pomodorod`: runs the daemon's tick, deliveries and XPC listener until launchd stops it.
@main
internal enum PomodoroDaemon {
  private static let directory = URL(fileURLWithPath: "/Library/Application Support/Pomodoro")

  internal static func main() throws {
    let log = Logger(subsystem: "local.pomodoro", category: "daemon")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let activity = ActivityLog(url: directory.appending(path: ActivityLog.fileName))

    let service = DaemonService(
      clock: MachContinuousClock(),
      host: SystemHost(),
      http: URLSessionHTTPClient(),
      store: FileDaemonStore(directory: directory),
      bootSession: BootSession.current()
    ) { entry in
      do {
        try activity.append(entry, at: Date())
      } catch {
        log.fault("activity log not written: \(error, privacy: .public)")
      }
      switch entry {
      case .tamper(let tamper):
        log.error("tamper \(tamper.trigger): \(String(describing: tamper), privacy: .public)")

      case .storeFailed(let detail):
        log.fault("\(detail, privacy: .public)")

      default:
        log.notice("\(String(describing: entry), privacy: .public)")
      }
    }

    let delegate = DaemonListenerDelegate(service: service)
    let listener = NSXPCListener(machServiceName: DaemonXPC.machServiceName)
    listener.delegate = delegate
    listener.resume()

    let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "local.pomodoro.tick"))
    timer.schedule(deadline: .now(), repeating: .seconds(1))
    // main() is main-actor code; without @Sendable this handler inherits that isolation and traps on the tick queue.
    timer.setEventHandler { @Sendable in service.tick() }
    timer.resume()

    // One delivery pass at a time, so a slow network never sends the same push twice.
    Task {
      while true {
        await service.deliver()
        try? await Task.sleep(for: .seconds(1))
      }
    }

    dispatchMain()
  }
}
