import CoreGraphics
import Testing

@testable import PomodoroCore

private let kLaptopWidth: CGFloat = 1_512

private let kLaptopHeight: CGFloat = 982

private let kMonitorWidth: CGFloat = 2_560

private let kMonitorHeight: CGFloat = 1_440

private let kLaptop = CGRect(x: 0, y: 0, width: kLaptopWidth, height: kLaptopHeight)

/// Sits to the right of the laptop screen.
private let kMonitor = CGRect(x: kLaptopWidth, y: 0, width: kMonitorWidth, height: kMonitorHeight)

@MainActor
@Suite
internal final class SelfTestTests {
  private let lock = MemoryLock(screens: [kLaptop, kMonitor])
  private let wait = HeldSleep()
  private let selfTest: SelfTest
  private var reported: [[SelfTestFailure]] = []

  internal init() {
    selfTest = SelfTest(lock: lock) { [wait] _ in await wait.sleep() }
    selfTest.onFailure = { [weak self] in self?.reported.append($0) }
  }

  /// One run from start to end.
  private func run() async -> [SelfTestFailure] {
    let run = selfTest.run()
    await wait.end()
    return await run.value
  }

  @Test
  internal func passesWhenEveryScreenIsCoveredAndTheTapIsOn() async {
    let run = selfTest.run()
    #expect(lock.shields == [kLaptop, kMonitor])
    await wait.end()
    #expect(await run.value.isEmpty)
    #expect(reported.isEmpty)
    #expect(lock.shields.isEmpty)
    #expect(!lock.tapEnabled)
  }

  @Test
  internal func flagsAnUncoveredScreen() async {
    lock.cover = { _ in [kLaptop] }
    #expect(await run() == [.screenUncovered(index: 1)])
    #expect(reported == [[.screenUncovered(index: 1)]])
  }

  @Test
  internal func flagsAShieldSmallerThanItsScreen() async {
    lock.screens = [kLaptop]
    lock.cover = { _ in [CGRect(x: 0, y: 0, width: 1_512, height: 900)] }
    #expect(await run() == [.screenUncovered(index: 0)])
  }

  @Test
  internal func flagsATapThatIsOff() async {
    lock.isGranted = false
    #expect(await run() == [.tapOff])
  }

  @Test
  internal func flagsNoScreens() async {
    lock.screens = []
    #expect(await run() == [.noScreens])
  }

  @Test
  internal func anyPassClearsTheLastFailures() async {
    lock.isGranted = false
    _ = await run()
    #expect(selfTest.failures == [.tapOff])
    lock.isGranted = true
    _ = await run()
    #expect(selfTest.failures.isEmpty)
    #expect(reported == [[.tapOff]])
  }

  @Test
  internal func overlappingRunsShareOneCheckOfTheNewestShields() async {
    let first = selfTest.run()
    await wait.end()
    lock.cover = { _ in [kLaptop] }
    let second = selfTest.run()
    await wait.end()
    #expect(await first.value == [.screenUncovered(index: 1)])
    #expect(await second.value == [.screenUncovered(index: 1)])
    #expect(reported == [[.screenUncovered(index: 1)]])
  }

  @Test
  internal func aRunDuringALockChecksThatLockAtOnce() async {
    lock.start(selfTest)
    lock.cover = { _ in [] }
    #expect(await selfTest.run().value.isEmpty)
    #expect(lock.shields == [kLaptop, kMonitor])
  }

  @Test
  internal func aLockThatStartsMidRunIsCheckedAndStaysUp() async {
    let run = selfTest.run()
    lock.cover = { _ in [kLaptop] }
    lock.start(selfTest)
    await wait.end()
    #expect(await run.value == [.screenUncovered(index: 1)])
    #expect(lock.shields == [kLaptop])
    #expect(lock.tapEnabled)
  }

  @Test
  internal func aLockThatStartsAndLiftsMidRunIsNoFailure() async {
    let run = selfTest.run()
    lock.start(selfTest)
    lock.lift(selfTest)
    await wait.end()
    #expect(await run.value.isEmpty)
    #expect(reported.isEmpty)
  }

  @Test
  internal func aFaultyLockThatLiftsMidRunIsReportedOnce() async {
    let run = selfTest.run()
    lock.cover = { _ in [kLaptop] }
    lock.start(selfTest)
    lock.lift(selfTest)
    #expect(reported == [[.screenUncovered(index: 1)]])
    await wait.end()
    #expect(await run.value == [.screenUncovered(index: 1)])
    #expect(reported.count == 1)
  }

  @Test
  internal func aLockThatStartsWithoutItsTapIsReportedUntilOneStartsWithIt() {
    lock.isGranted = false
    lock.start(selfTest)
    #expect(selfTest.failures == [.tapOff])
    #expect(reported == [[.tapOff]])
    lock.lift(selfTest)
    lock.isGranted = true
    lock.start(selfTest)
    #expect(selfTest.failures.isEmpty)
    #expect(reported.count == 1)
  }

  @Test
  internal func aLockThatStartsWithItsTapKeepsAScreenFailure() async {
    lock.cover = { _ in [kLaptop] }
    _ = await run()
    lock.start(selfTest)
    #expect(selfTest.failures == [.screenUncovered(index: 1)])
  }

  @Test(arguments: [
    (SelfTestFailure.noScreens, "No screens found"),
    (.screenUncovered(index: 1), "Screen 2 is not covered by a lock window"),
    (.tapOff, "Keyboard event tap is off; turn on Pomodoro in Device Control and Data Access"),
  ])
  internal func failuresDescribeThemselves(failure: SelfTestFailure, text: String) {
    #expect(failure.description == text)
  }

  deinit {
    // Holds only test values.
  }
}
