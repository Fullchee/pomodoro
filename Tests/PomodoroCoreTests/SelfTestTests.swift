import CoreGraphics
import PomodoroCore
import Testing

private let laptop = CGRect(x: 0, y: 0, width: 1512, height: 982)
private let monitor = CGRect(x: 1512, y: 0, width: 2560, height: 1440)

struct SelfTestTests {
  @Test func passesWhenEveryScreenIsCoveredAndTheTapIsOn() {
    #expect(SelfTest.check(screens: [laptop, monitor], shields: [monitor, laptop], tapEnabled: true).isEmpty)
  }

  @Test func flagsAnUncoveredScreen() {
    #expect(
      SelfTest.check(screens: [laptop, monitor], shields: [laptop], tapEnabled: true) == [
        .screenUncovered(index: 1)
      ])
  }

  @Test func flagsAShieldSmallerThanItsScreen() {
    let partial = CGRect(x: 0, y: 0, width: 1512, height: 900)
    #expect(SelfTest.check(screens: [laptop], shields: [partial], tapEnabled: true) == [.screenUncovered(index: 0)])
  }

  @Test func flagsATapThatIsOff() {
    #expect(SelfTest.check(screens: [laptop], shields: [laptop], tapEnabled: false) == [.tapOff])
  }

  @Test func flagsNoScreens() {
    #expect(SelfTest.check(screens: [], shields: [], tapEnabled: true) == [.noScreens])
  }

  @Test(arguments: [
    (SelfTestFailure.noScreens, "No screens found"),
    (.screenUncovered(index: 1), "Screen 2 is not covered by a lock window"),
    (.tapOff, "Keyboard event tap is off; grant Accessibility to Pomodoro"),
  ])
  func failuresDescribeThemselves(failure: SelfTestFailure, text: String) {
    #expect(failure.description == text)
  }
}
