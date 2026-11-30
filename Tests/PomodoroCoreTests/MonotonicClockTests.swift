import Foundation
import Testing

@testable import PomodoroCore

internal struct MonotonicClockTests {
  @Test
  internal func machClockCountsRealTime() {
    let clock = MachContinuousClock()
    let before = clock.now
    Thread.sleep(forTimeInterval: 0.05)
    #expect(clock.now - before >= .milliseconds(50))
  }

  @Test
  internal func fakeClockMovesOnlyWhenAdvanced() {
    let clock = FakeClock(start: MonotonicInstant(nanoseconds: 1_000))
    clock.advance(by: .seconds(90))
    #expect(clock.now == MonotonicInstant(nanoseconds: 90_000_001_000))
  }

  @Test
  internal func instantArithmeticRoundTrips() {
    let start = MonotonicInstant(nanoseconds: 5)
    #expect((start + .milliseconds(1_500)) - start == .milliseconds(1_500))
  }

  @Test
  internal func addingInPlaceMovesTheInstantLater() {
    var instant = MonotonicInstant(nanoseconds: 5)
    instant += .seconds(2)
    #expect(instant == MonotonicInstant(nanoseconds: 2_000_000_005))
  }

  @Test
  internal func minutesAreSixtySeconds() {
    #expect(Duration.minutes(3) == .seconds(180))
  }
}
