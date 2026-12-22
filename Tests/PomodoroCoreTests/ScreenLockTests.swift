import PomodoroCore
import Testing

internal struct ScreenLockTests {
  @Test
  internal func theSessionRunningTheTestsIsUnlocked() {
    #expect(!ScreenLock.sessionIsLocked())
  }
}
