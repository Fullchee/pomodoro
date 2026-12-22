import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct DaemonSyncStoreTests {
  @Test
  internal func theQueueSurvivesADaemonRestart() async throws {
    let first = try await syncing()
    first.http.goOffline(true)
    _ = await first.cli(.start(minutes: 10, label: "Code"))
    _ = await first.cli(.done)
    let second = try Harness(directory: first.directory, clock: first.fakeClock)
    await second.service.deliver()
    #expect(second.http.requests(to: kUploadPath).count == 1)
  }
}
