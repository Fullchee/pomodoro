import Foundation
import Synchronization
import Testing

@testable import PomoCLI
@testable import PomodoroCore

/// Runs `pomo` against a real `DaemonService` over the in-process transport.
internal final class Terminal: Sendable {
  private struct State {
    var out: [String] = []
    var err: [String] = []
    var passwords: [String?] = []
    var files: [String: Data] = [:]
  }

  /// Far below the real count, so tests that set a password stay fast.
  private static let passwordIterations = 1_000
  /// The app's connection; the CLI uses the transport's default, 1.
  private static let appConnection: DaemonService.ConnectionID = 7

  private let state = Mutex(State())

  internal let clock = FakeClock()

  internal let service: DaemonService

  internal var out: String { state.withLock { $0.out.joined(separator: "\n") } }

  internal var err: String { state.withLock { $0.err.joined(separator: "\n") } }

  /// A Mac with Calendar access: the app reports today's Mac Calendar as read.
  internal convenience init() throws {
    try self.init(macCalendarRead: true)
  }

  internal init(macCalendarRead: Bool) throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: "pomo-cli-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    service = DaemonService(
      clock: clock,
      host: StillHost(),
      http: SilentHTTP(),
      store: FileDaemonStore(directory: directory),
      bootSession: "boot",
      passwordIterations: Self.passwordIterations
    ) { _ in
      // The CLI tests check what pomo prints, not the daemon log.
    }
    if macCalendarRead {
      let busy = BusyTimes(day: JournalDay.of(StillHost().wallClock), events: [])
      _ = service.handle(.attachApp(Activity(idleSeconds: 0, call: .noCall, busy: busy)), from: Self.appConnection)
    }
  }

  internal func type(_ passwords: String?...) {
    state.withLock { $0.passwords = passwords }
  }

  internal func file(_ path: String, _ text: String) {
    state.withLock { $0.files[path] = Data(text.utf8) }
  }

  internal func run(_ arguments: String...) async -> Int32 {
    state.withLock { current in
      current.out = []
      current.err = []
    }
    let io = Pomo.Console(
      readFile: { path in
        guard let data = self.state.withLock({ $0.files[path] }) else { throw CocoaError(.fileNoSuchFile) }
        return data
      },
      readPassword: { _ in self.state.withLock { $0.passwords.isEmpty ? nil : $0.passwords.removeFirst() } },
      out: { line in self.state.withLock { $0.out.append(line) } },
      err: { line in self.state.withLock { $0.err.append(line) } }
    )
    return await Pomo.run(arguments, client: DaemonClient(transport: InProcessTransport(service: service)), io: io)
  }

  deinit {
    // Nothing to release: the temp directory is left for the OS to clean up.
  }
}
