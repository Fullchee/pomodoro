import Testing

@testable import PomodoroCore

private let kTooLong = 60

private let kSecondsPerHour = 3_600.0

internal struct DaemonRefusalTests {
  internal enum Doing: Sendable {
    case idle
    case onBreak
    case onReviewedBreak
    case working

    internal func reach(_ daemon: Harness) async {
      switch self {
      case .idle:
        _ = await daemon.poll(.quiet)

      case .working:
        _ = await daemon.poll(.quiet)
        _ = await daemon.cli(.start(minutes: 20, label: "Code"))

      case .onBreak:
        await PomodoroCoreTests.onBreak(daemon)

      case .onReviewedBreak:
        await PomodoroCoreTests.onBreak(daemon)
        _ = await daemon.app(.review(.yes))
      }
    }
  }

  @Test(arguments: [
    (Doing.idle, DaemonRequest.done, DaemonError.notWorking),
    (.onBreak, .done, .notWorking),
    (.idle, .extend, .notWorking),
    (.working, .start(minutes: 20, label: "Email"), .notIdle),
    (.onBreak, .plan(.single(label: "Email", minutes: 20)), .notIdle),
    (
      .idle, .start(minutes: kTooLong, label: "Email"),
      .invalidPlan(.sectionTooLong(index: 0, minutes: kTooLong))
    ),
    (.idle, .setIntention("  "), .emptyIntention),
    (.onBreak, .setIntention(""), .emptyIntention),
    (.working, .review(.yes), .reviewNotDue),
    (.onReviewedBreak, .review(.no), .reviewNotDue),
    (.idle, .extendBreak, .notOnBreak),
    (.working, .extendBreak, .notOnBreak),
  ])
  internal func aRefusedRequestSaysWhyAndRecordsNothing(
    doing: Doing, request: DaemonRequest, refusal: DaemonError
  ) async throws {
    let daemon = try await syncing()
    await doing.reach(daemon)
    let logged = daemon.log.all.count
    let journal = daemon.saved.journal
    let phase = await daemon.status()?.phase
    #expect(await daemon.app(request) == .failure(refusal))
    #expect(daemon.log.all.count == logged)
    #expect(daemon.saved.journal == journal)
    #expect(await daemon.status()?.phase == phase)
  }

  @Test
  internal func extendingACallHoldJournalsTheExtensionThenTheHoldsEnd() async throws {
    let daemon = try await syncing()
    daemon.host.moveWallClock(by: 7 * kSecondsPerHour)
    _ = await daemon.poll(.onZoom)
    _ = await daemon.cli(.start(minutes: 10, label: "Code"))
    daemon.fakeClock.advance(by: .seconds(600))
    #expect(await daemon.poll(.onZoom)?.phase == .callHold)
    _ = await daemon.cli(.extend)
    #expect(daemon.saved.journal.events.map(\.type).suffix(2) == ["extended", "call-hold-ended"])
  }
}
