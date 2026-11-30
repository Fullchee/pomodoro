import Foundation
import OSLog
import PomodoroCore

let log = Logger(subsystem: "local.pomodoro", category: "daemon")
let directory = URL(fileURLWithPath: "/Library/Application Support/Pomodoro")
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

let service = DaemonService(
  clock: MachContinuousClock(), store: FileDaemonStore(directory: directory), bootSession: BootSession.current()
) { entry in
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
timer.setEventHandler { service.tick() }
timer.resume()

dispatchMain()
