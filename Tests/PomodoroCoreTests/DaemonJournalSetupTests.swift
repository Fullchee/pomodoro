import Foundation
import Testing

@testable import PomodoroCore

internal struct DaemonJournalSetupTests {
  @Test
  internal func savedWithoutAPasswordYet() async throws {
    let daemon = try Harness()
    #expect(await daemon.cli(.setJournal(kJournalConfig, password: "")) == .ok)
    #expect(try daemon.store.loadConfig()?.journal == kJournalConfig)
  }

  @Test
  internal func needsThePasswordOnceSet() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.setPassword(current: nil, new: "holder"))
    #expect(await daemon.cli(.setJournal(kJournalConfig, password: "x")) == .failure(.wrongPassword))
  }

  @Test
  internal func refusesABadConfig() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.setPassword(current: nil, new: "holder"))
    var config = kJournalConfig
    config.device = "My Mac"
    guard case .failure(.invalidJournal) = await daemon.cli(.setJournal(config, password: "holder")) else {
      Issue.record("expected the device name to be refused")
      return
    }
  }

  @Test
  internal func savedInTheConfigAndLogged() async throws {
    let daemon = try await syncing()
    #expect(try daemon.store.loadConfig()?.journal == kJournalConfig)
    #expect(daemon.log.all.contains(.journalSet))
  }

  @Test
  internal func turningItOffStopsSync() async throws {
    let daemon = try await syncing()
    #expect(await daemon.cli(.setJournal(nil, password: "holder")) == .ok)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    await daemon.service.deliver()
    #expect(daemon.http.requests.isEmpty)
  }
}
