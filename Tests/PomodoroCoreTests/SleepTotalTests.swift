import Foundation
import PomodoroCore
import Testing

@Suite
internal struct SleepTotalTests {
  @Test
  internal func machClockSleepTotalIsNotNegative() {
    #expect(MachContinuousClock().totalSleep >= .zero)
  }

  @Test
  internal func fakeClockSleepCountsAsTimeAndSleep() {
    let clock = FakeClock()
    clock.advance(by: .seconds(10))
    clock.sleep(for: .seconds(30))
    #expect(clock.now == MonotonicInstant(nanoseconds: 40_000_000_000))
    #expect(clock.totalSleep == .seconds(30))
  }

  @Test
  internal func instantMinusDuration() {
    #expect(MonotonicInstant(nanoseconds: 5_000) - .nanoseconds(2_000) == MonotonicInstant(nanoseconds: 3_000))
  }
}
