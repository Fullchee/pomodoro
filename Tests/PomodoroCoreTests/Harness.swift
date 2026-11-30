import Foundation
import PomodoroCore
import Synchronization
import Testing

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
  internal let store: FileDaemonStore
  internal let service: DaemonService

  internal var tamperRecords: [TamperRecord] {
    get throws { try TamperLog(url: store.directory.appending(path: TamperLog.fileName)).records() }
  }

  /// A fresh daemon on its first boot.
  internal init() throws {
    try self.init(store: nil, bootSession: Self.firstBoot, clock: FakeClock(), http: FakeHTTP())
  }

  internal init(http: FakeHTTP) throws {
    try self.init(store: nil, bootSession: Self.firstBoot, clock: FakeClock(), http: http)
  }

  /// A daemon reading an earlier daemon's files, as after a restart within one boot.
  internal init(store: FileDaemonStore) throws {
    try self.init(store: store, bootSession: Self.firstBoot, clock: FakeClock(), http: FakeHTTP())
  }

  internal init(store: FileDaemonStore, bootSession: String) throws {
    try self.init(store: store, bootSession: bootSession, clock: FakeClock(), http: FakeHTTP())
  }

  internal init(store: FileDaemonStore, clock: FakeClock) throws {
    try self.init(store: store, bootSession: Self.firstBoot, clock: clock, http: FakeHTTP())
  }

  private init(store existing: FileDaemonStore?, bootSession: String, clock: FakeClock, http: FakeHTTP) throws {
    self.store = try existing ?? FileDaemonStore(directory: temporaryDirectory())
    fakeClock = clock
    host = FakeHost(clock: clock)
    self.http = http
    let recorder = log
    service = DaemonService(
      clock: clock,
      host: host,
      http: http,
      store: store,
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
