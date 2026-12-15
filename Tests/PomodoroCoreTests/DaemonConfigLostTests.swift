import Foundation
import Testing

@testable import PomodoroCore

/// Losing config.json must not reset the password: that would let me set my own.
internal struct DaemonConfigLostTests {
  private static let settingsRequests: [DaemonRequest] = [
    .setPassword(current: nil, new: "mine"),
    .changeSetting(name: "breakMinutes", value: 1, password: "mine"),
    .setAlerts(AlertConfig(), password: "mine"),
    .authorizeUninstall(password: "mine"),
    .setJournal(nil, password: "mine"),
    .setMeetingPatterns(["Standup"], password: "mine"),
  ]
  private static let configLostTrigger = 10

  @Test
  internal func deletedConfigLocksSettings() async throws {
    let store = try await storeWithPassword()
    try FileManager.default.removeItem(at: store.directory.appending(path: "config.json"))
    let daemon = try Harness(store: store)
    for request in Self.settingsRequests {
      #expect(await daemon.cli(request) == .failure(.configLost))
    }
    #expect(daemon.log.tampers == [.configLost])
    #expect(try daemon.tamperRecords.map(\.trigger) == [Self.configLostTrigger])
  }

  @Test
  internal func unreadableConfigLocksSettings() async throws {
    let daemon = try Harness()
    try Data("{".utf8).write(to: daemon.store.directory.appending(path: "config.json"))
    let restarted = try Harness(store: daemon.store)
    #expect(await restarted.cli(.setPassword(current: nil, new: "mine")) == .failure(.configLost))
    #expect(restarted.log.tampers == [.configLost])
  }

  @Test
  internal func lockedSettingsStillRunTheTimer() async throws {
    let store = try await storeWithPassword()
    try FileManager.default.removeItem(at: store.directory.appending(path: "config.json"))
    let daemon = try Harness(store: store)
    #expect(await daemon.cli(.start(minutes: 20, label: "Code")) != .failure(.configLost))
    #expect(await daemon.status()?.phase != .idle)
  }

  @Test
  internal func installFromBeforeTheMarkerGetsIt() async throws {
    let store = try await storeWithPassword()
    try FileManager.default.removeItem(at: store.directory.appending(path: "password-set"))
    _ = try Harness(store: store)
    #expect(store.passwordWasSet)
    try FileManager.default.removeItem(at: store.directory.appending(path: "config.json"))
    let restarted = try Harness(store: store)
    #expect(await restarted.cli(.setPassword(current: nil, new: "mine")) == .failure(.configLost))
  }

  @Test
  internal func freshInstallCanSetAPassword() async throws {
    let daemon = try Harness()
    #expect(!daemon.store.passwordWasSet)
    #expect(await daemon.cli(.setPassword(current: nil, new: "holder")) == .ok)
    #expect(daemon.log.tampers.isEmpty)
  }

  @Test
  internal func intactConfigIsNotLost() async throws {
    let store = try await storeWithPassword()
    let daemon = try Harness(store: store)
    #expect(await daemon.cli(.setPassword(current: "holder", new: "next")) == .ok)
    #expect(daemon.log.tampers.isEmpty)
  }

  @Test
  internal func configLostHasItsOwnTrigger() {
    #expect(Tamper.configLost.trigger == Self.configLostTrigger)
    #expect(Tamper.configLost.slug == "config-lost")
    #expect(DaemonError.configLost.description.contains("by hand"))
  }

  private func storeWithPassword() async throws -> FileDaemonStore {
    let daemon = try Harness()
    #expect(await daemon.cli(.setPassword(current: nil, new: "holder")) == .ok)
    #expect(daemon.store.passwordWasSet)
    return daemon.store
  }
}
