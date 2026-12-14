import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct DaemonCallTests {
  private func runningOut() async throws -> Harness {
    let daemon = try Harness()
    _ = await daemon.poll(.quiet)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    daemon.fakeClock.advance(by: .seconds(600))
    return daemon
  }

  @Test
  internal func aCallDelaysTheLock() async throws {
    let daemon = try await runningOut()
    #expect(await daemon.poll(.onZoom)?.phase == .callHold)
    #expect(daemon.log.all.contains(.callHeld(.zoom)))
    daemon.fakeClock.advance(by: .seconds(120))
    #expect(await daemon.poll(.onZoom)?.phase == .callHold)
    let afterCall = await daemon.poll(.quiet)
    #expect(afterCall?.phase == .onBreak)
    #expect(afterCall?.remainingSeconds == 300)
  }

  @Test
  internal func theCapLocksDuringACall() async throws {
    let daemon = try await runningOut()
    _ = await daemon.poll(.onZoom)
    daemon.fakeClock.advance(by: .seconds(30 * 60))
    #expect(await daemon.poll(.onZoom)?.phase == .onBreak)
    #expect(daemon.log.tampers.isEmpty)
  }

  @Test
  internal func dictationIsNotACall() async throws {
    let daemon = try await runningOut()
    let hex = CallReading(micInUse: true, cameraInUse: false, micApps: ["com.kitlangton.Hex"])
    #expect(await daemon.poll(Activity(idleSeconds: Activity.quiet.idleSeconds, call: hex))?.phase == .onBreak)
  }

  @Test
  internal func aStaleReportIsNotACall() async throws {
    let daemon = try Harness()
    _ = await daemon.poll(.onZoom)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    daemon.fakeClock.advance(by: .seconds(600))
    #expect(await daemon.status()?.phase == .onBreak)
  }

  @Test
  internal func walkingAwayCountsAsABreak() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.start(minutes: 25, label: "Read"))
    daemon.fakeClock.advance(by: .seconds(8 * 60))
    #expect(await daemon.poll(Activity(idleSeconds: 5 * 60, call: .noCall))?.phase == .idle)
    #expect(
      daemon.log.all.contains(
        .timeline(.sectionEnded(label: "Read", outcome: .rested, at: MonotonicInstant(nanoseconds: 180_000_000_000)))
      ))
  }

  @Test
  internal func idleInACallIsNotABreak() async throws {
    let daemon = try Harness()
    _ = await daemon.cli(.start(minutes: 25, label: "Call"))
    daemon.fakeClock.advance(by: .seconds(8 * 60))
    #expect(await daemon.poll(Activity(idleSeconds: 7 * 60, call: .zoom))?.phase == .working)
  }
}
