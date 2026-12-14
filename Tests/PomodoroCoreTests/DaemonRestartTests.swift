import Foundation
import PomodoroCore
import Synchronization
import Testing

@Suite
internal struct DaemonRestartTests {
  @Test
  internal func restartInTheSameBootRestoresTheSection() async throws {
    let first = try Harness()
    _ = await first.cli(.start(minutes: 20, label: "Keep"))
    first.fakeClock.advance(by: .seconds(60))
    let second = try Harness(store: first.store, clock: first.fakeClock)
    let status = await second.status()
    #expect(status?.section?.label == "Keep")
    #expect(status?.remainingSeconds == 19 * 60)
  }

  @Test
  internal func sleepWhileTheDaemonWasDownStillCounts() async throws {
    let first = try Harness()
    _ = await first.cli(.start(minutes: 20, label: "Keep"))
    first.fakeClock.sleep(for: .seconds(6 * 60))
    let second = try Harness(store: first.store, clock: first.fakeClock)
    #expect(await second.status()?.phase == .idle)
  }

  @Test
  internal func rebootDuringABreakIsTrigger5() async throws {
    let first = try Harness()
    _ = await first.app(.attachApp(.quiet))
    _ = await first.cli(.start(minutes: 20, label: "Code"))
    _ = await first.cli(.done)
    let second = try Harness(store: first.store, bootSession: "boot-2")
    #expect(second.log.tampers == [.restartDuringBreak])
    #expect(await second.status()?.phase == .idle)
    let third = try Harness(store: first.store, bootSession: "boot-2")
    #expect(third.log.tampers.isEmpty)
  }

  @Test
  internal func rebootWhileWorkingStartsIdleQuietly() async throws {
    let first = try Harness()
    _ = await first.cli(.start(minutes: 20, label: "Code"))
    let second = try Harness(store: first.store, bootSession: "boot-2")
    #expect(second.log.all.isEmpty)
    #expect(await second.status()?.phase == .idle)
  }

  @Test
  internal func corruptFilesFallBackAndAreLogged() async throws {
    let store = FileDaemonStore(directory: try temporaryDirectory())
    try Data("{".utf8).write(to: store.directory.appending(path: "config.json"))
    try Data("{".utf8).write(to: store.directory.appending(path: "timeline.json"))
    try Data("{".utf8).write(to: store.directory.appending(path: "journal.json"))
    let daemon = try Harness(store: store)
    let failures = daemon.log.all.filter { entry in
      if case .storeFailed = entry { true } else { false }
    }
    #expect(failures.count == 3)
    #expect(daemon.log.tampers == [.configLost])
    #expect(await daemon.status()?.phase == .idle)
  }

  @Test
  internal func failedSavesAreLogged() async throws {
    let missing = FileDaemonStore(directory: try temporaryDirectory().appending(path: "gone"))
    let daemon = try Harness(store: missing)
    _ = await daemon.cli(.start(minutes: 20, label: "Code"))
    _ = await daemon.cli(.setPassword(current: nil, new: "pw"))
    let failures = daemon.log.all.compactMap { if case .storeFailed(let detail) = $0 { detail } else { nil } }
    #expect(failures.count == 5)
    #expect(failures.contains { $0.hasPrefix("password marker not saved") })
    #expect(failures.first?.hasPrefix("tamper log unavailable") == true)
    #expect(failures.contains { $0.hasPrefix("journal queue not saved") })
  }

  @Test
  internal func shortSleepsBeforeAndAfterARestartStayApart() async throws {
    let first = try Harness()
    _ = await first.cli(.start(minutes: 25, label: "Keep"))
    first.fakeClock.sleep(for: .seconds(3 * 60))
    #expect(await first.status()?.phase == .working)
    let second = try Harness(store: first.store, clock: first.fakeClock)
    first.fakeClock.sleep(for: .seconds(3 * 60))
    #expect(await second.status()?.phase == .working)
  }
}
