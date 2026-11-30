import Foundation
import PomodoroCore
import Testing

struct MonotonicClockTests {
  @Test func machClockCountsRealTime() throws {
    let clock = MachContinuousClock()
    let before = clock.now
    Thread.sleep(forTimeInterval: 0.05)
    #expect(clock.now - before >= .milliseconds(50))
  }

  @Test func fakeClockMovesOnlyWhenAdvanced() {
    let clock = FakeClock(start: MonotonicInstant(nanoseconds: 1_000))
    clock.advance(by: .seconds(90))
    #expect(clock.now == MonotonicInstant(nanoseconds: 90_000_001_000))
  }

  @Test func instantArithmeticRoundTrips() {
    let start = MonotonicInstant(nanoseconds: 5)
    #expect((start + .milliseconds(1500)) - start == .milliseconds(1500))
  }
}

struct SleepTotalTests {
  @Test func machClockSleepTotalIsNotNegative() {
    #expect(MachContinuousClock().totalSleep >= .zero)
  }

  @Test func fakeClockSleepCountsAsTimeAndSleep() {
    let clock = FakeClock()
    clock.advance(by: .seconds(10))
    clock.sleep(for: .seconds(30))
    #expect(clock.now == MonotonicInstant(nanoseconds: 40_000_000_000))
    #expect(clock.totalSleep == .seconds(30))
  }

  @Test func instantMinusDuration() {
    #expect(MonotonicInstant(nanoseconds: 5_000) - .nanoseconds(2_000) == MonotonicInstant(nanoseconds: 3_000))
  }
}
