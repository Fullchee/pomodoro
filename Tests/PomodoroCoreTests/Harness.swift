import Foundation
import Synchronization
import Testing

@testable import PomodoroCore

/// A daemon wired to a fake clock, host and HTTP client, a temp directory and the in-process transport.
internal struct Harness {
  internal static let appConnection = 7
  internal static let cliConnection = 8
  internal static let firstBoot = "boot-1"
  /// Far below the real count, so tests that set a password stay fast.
  private static let passwordIterations = 1_000

  internal let fakeClock: FakeClock
  internal let host: FakeHost
  internal let http: FakeHTTP
  internal let log = LogRecorder()
  internal let directory: URL
  internal let service: DaemonService

  internal var tamperRecords: [TamperRecord] {
    get throws { try TamperLog(url: directory.appending(path: TamperLog.fileName)).records() }
  }

  /// What a daemon restarted in the first boot would find on disk.
  internal var saved: SavedState {
    FileDaemonStore(directory: directory, bootSession: Self.firstBoot) { _ in
      // The daemon under test logs its own failures.
    }
    .restore(clockSleep: .zero)
  }

  /// A fresh daemon on its first boot.
  internal init() throws {
    try self.init(directory: nil, bootSession: Self.firstBoot, clock: FakeClock(), http: FakeHTTP())
  }

  internal init(http: FakeHTTP) throws {
    try self.init(directory: nil, bootSession: Self.firstBoot, clock: FakeClock(), http: http)
  }

  /// A daemon reading an earlier daemon's files, as after a restart within one boot.
  internal init(directory: URL) throws {
    try self.init(directory: directory, bootSession: Self.firstBoot, clock: FakeClock(), http: FakeHTTP())
  }

  internal init(directory: URL, bootSession: String) throws {
    try self.init(directory: directory, bootSession: bootSession, clock: FakeClock(), http: FakeHTTP())
  }

  internal init(directory: URL, clock: FakeClock) throws {
    try self.init(directory: directory, bootSession: Self.firstBoot, clock: clock, http: FakeHTTP())
  }

  private init(directory existing: URL?, bootSession: String, clock: FakeClock, http: FakeHTTP) throws {
    directory = try existing ?? temporaryDirectory()
    fakeClock = clock
    host = FakeHost(clock: clock)
    self.http = http
    let recorder = log
    service = DaemonService(
      clock: clock,
      host: host,
      http: http,
      directory: directory,
      bootSession: bootSession,
      passwordIterations: Self.passwordIterations
    ) { recorder.record($0) }
  }

  /// The app's poll with this activity.
  internal func poll(_ activity: Activity) async -> Status? {
    if case .status(let status) = await app(.attachApp(activity)) {
      status
    } else {
      nil
    }
  }

  internal func cli(_ request: DaemonRequest) async -> DaemonResponse {
    await DaemonClient(transport: InProcessTransport(service: service, connection: Self.cliConnection)).send(request)
  }

  internal func app(_ request: DaemonRequest) async -> DaemonResponse {
    await DaemonClient(transport: InProcessTransport(service: service, connection: Self.appConnection)).send(request)
  }

  internal func status() async -> Status? {
    if case .status(let status) = await cli(.status) { status } else { nil }
  }
}
