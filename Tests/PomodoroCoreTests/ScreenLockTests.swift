import PomodoroCore
import Testing

internal struct ScreenLockTests {
  @Test
  internal func aLockedSessionTookTheFront() {
    #expect(ScreenLock.tookFront(frontmost: "com.apple.Safari", sessionLocked: true))
  }

  @Test
  internal func theLoginWindowTookTheFrontBeforeTheSessionReportsLocked() {
    #expect(ScreenLock.tookFront(frontmost: "com.apple.loginwindow", sessionLocked: false))
  }

  @Test
  internal func anotherAppIsAnEscape() {
    #expect(!ScreenLock.tookFront(frontmost: "com.apple.Safari", sessionLocked: false))
  }

  @Test
  internal func anUnknownAppIsAnEscape() {
    #expect(!ScreenLock.tookFront(frontmost: nil, sessionLocked: false))
  }

  @Test
  internal func theSessionRunningTheTestsIsUnlocked() {
    #expect(!ScreenLock.sessionIsLocked())
  }
}
