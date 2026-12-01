import CoreGraphics
import PomodoroCore
import Testing

private let kLaptopWidth: CGFloat = 1_512

private let kLaptopHeight: CGFloat = 982

private let kMonitorWidth: CGFloat = 2_560

private let kMonitorHeight: CGFloat = 1_440

private let kLaptop = CGRect(x: 0, y: 0, width: kLaptopWidth, height: kLaptopHeight)

/// Sits to the right of the laptop screen.
private let kMonitor = CGRect(x: kLaptopWidth, y: 0, width: kMonitorWidth, height: kMonitorHeight)

internal struct SelfTestTests {
  @Test
  internal func passesWhenEveryScreenIsCoveredAndTheTapIsOn() {
    #expect(SelfTest.check(screens: [kLaptop, kMonitor], shields: [kMonitor, kLaptop], tapEnabled: true).isEmpty)
  }

  @Test
  internal func flagsAnUncoveredScreen() {
    #expect(
      SelfTest.check(screens: [kLaptop, kMonitor], shields: [kLaptop], tapEnabled: true) == [
        .screenUncovered(index: 1)
      ])
  }

  @Test
  internal func flagsAShieldSmallerThanItsScreen() {
    let partial = CGRect(x: 0, y: 0, width: 1_512, height: 900)
    #expect(SelfTest.check(screens: [kLaptop], shields: [partial], tapEnabled: true) == [.screenUncovered(index: 0)])
  }

  @Test
  internal func flagsATapThatIsOff() {
    #expect(SelfTest.check(screens: [kLaptop], shields: [kLaptop], tapEnabled: false) == [.tapOff])
  }

  @Test
  internal func flagsNoScreens() {
    #expect(SelfTest.check(screens: [], shields: [], tapEnabled: true) == [.noScreens])
  }

  @Test(arguments: [
    (SelfTestFailure.noScreens, "No screens found"),
    (.screenUncovered(index: 1), "Screen 2 is not covered by a lock window"),
    (.tapOff, "Keyboard event tap is off; turn on Pomodoro in Device Control and Data Access"),
  ])
  internal func failuresDescribeThemselves(failure: SelfTestFailure, text: String) {
    #expect(failure.description == text)
  }
}
