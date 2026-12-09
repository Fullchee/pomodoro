import Foundation
import PomodoroCore
import Synchronization
import Testing

@Suite
internal struct DaemonTransportTests {
  @Test
  internal func unreachableDaemonIsAFailure() async {
    let response = await DaemonClient(transport: BrokenTransport()).send(.status)
    guard case .failure(.unreachable) = response else {
      Issue.record("expected unreachable, got \(response)")
      return
    }
  }

  @Test
  internal func unreadableRequestIsABadRequest() throws {
    let daemon = try Harness()
    let reply = InProcessTransport(service: daemon.service).send(Data("nope".utf8))
    let response = try JSONDecoder().decode(DaemonResponse.self, from: reply)
    guard case .failure(.badRequest) = response else {
      Issue.record("expected badRequest, got \(response)")
      return
    }
  }

  /// A real NSXPC round trip through an anonymous listener: the same delegate and interface the daemon registers.
  @Test
  internal func xpcRoundTripAndDisconnect() async throws {
    let daemon = try Harness()
    let delegate = DaemonListenerDelegate(service: daemon.service) { $0 == getpid() }
    let listener = NSXPCListener.anonymous()
    listener.delegate = delegate
    listener.resume()
    defer { listener.invalidate() }

    do {
      let client = DaemonClient(transport: XPCTransport(NSXPCConnection(listenerEndpoint: listener.endpoint)))
      guard case .status(let status) = await client.send(.attachApp(.quiet)) else {
        Issue.record("expected a status over XPC")
        return
      }
      #expect(status.phase == .idle)
      _ = await daemon.cli(.start(minutes: 10, label: "Over XPC"))
      _ = await daemon.cli(.done)
      guard case .status(let onBreak) = await client.send(.status) else {
        Issue.record("expected a status over XPC")
        return
      }
      #expect(onBreak.phase == .onBreak)
      #expect(daemon.log.tampers.isEmpty)
    }
    // The client is gone, so its connection invalidates as if the app were killed.
    for _ in 0..<100 where daemon.log.tampers.isEmpty {
      try await Task.sleep(for: .milliseconds(20))
    }
    #expect(daemon.log.tampers == [.appGoneDuringBreak])
  }

  /// Another process posing as the app could keep a break with no lock from being trigger 1.
  @Test
  internal func onlyTheLockAppMayAttach() async throws {
    let daemon = try Harness()
    let impostor = DaemonClient(
      transport: InProcessTransport(service: daemon.service, connection: Harness.appConnection, isLockApp: false)
    )
    #expect(await impostor.send(.attachApp(.quiet)) == .failure(.notLockApp))
    #expect(DaemonError.notLockApp.description.contains(LockApp.executablePath))
    #expect(await impostor.send(.status) != .failure(.notLockApp))
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    _ = await daemon.cli(.done)
    #expect(daemon.log.tampers == [.appGoneDuringBreak])
  }

  @Test
  internal func theXPCListenerAsksWhoIsConnecting() async throws {
    let daemon = try Harness()
    let delegate = DaemonListenerDelegate(service: daemon.service) { _ in false }
    let listener = NSXPCListener.anonymous()
    listener.delegate = delegate
    listener.resume()
    defer { listener.invalidate() }
    let client = DaemonClient(transport: XPCTransport(NSXPCConnection(listenerEndpoint: listener.endpoint)))
    #expect(await client.send(.attachApp(.quiet)) == .failure(.notLockApp))
  }

  @Test
  internal func onlyTheInstalledBinaryIsTheLockApp() {
    #expect(LockApp.executable(of: getpid()) != nil)
    #expect(!LockApp.isInstalledApp(getpid()))
    #expect(LockApp.executable(of: -1) == nil)
  }
}
