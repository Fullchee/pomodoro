import PomodoroCore
import Testing

/// The Front check on the Break lock and the Start lock, with the macOS lock screen up or not.
internal struct FrontCheckTests {
  @Test(arguments: [
    (FrontEvent.appActivated(bundleID: "com.apple.Safari", isPomodoro: false), "app activated: com.apple.Safari"),
    (.appActivated(bundleID: nil, isPomodoro: false), "app activated: unknown app"),
    (.resignedActive(frontmost: "com.apple.Safari"), "app resigned active"),
    (.inactiveAtTick(frontmost: nil), "app inactive at tick"),
  ])
  internal func aFrontLostOnABreakIsAnEscapeAndIsTakenBack(event: FrontEvent, reason: String) {
    let check = FrontCheck(event, lock: kBreakLock, sessionLocked: false)
    #expect(check.escape == reason)
    #expect(check.takesFrontBack)
  }

  @Test(arguments: [
    FrontEvent.appActivated(bundleID: "com.apple.Safari", isPomodoro: false),
    .resignedActive(frontmost: "com.apple.Safari"),
    .inactiveAtTick(frontmost: "com.apple.Safari"),
  ])
  internal func theLockScreenKeepsTheFrontWithoutAnEscape(event: FrontEvent) {
    let check = FrontCheck(event, lock: kBreakLock, sessionLocked: true)
    #expect(check.escape == nil)
    #expect(!check.takesFrontBack)
  }

  @Test(arguments: [
    FrontEvent.appActivated(bundleID: "com.apple.loginwindow", isPomodoro: false),
    .resignedActive(frontmost: "com.apple.loginwindow"),
    .inactiveAtTick(frontmost: "com.apple.loginwindow"),
  ])
  internal func aLoginWindowDialogIsNoEscapeButLosesTheFront(event: FrontEvent) {
    let check = FrontCheck(event, lock: kBreakLock, sessionLocked: false)
    #expect(check.escape == nil)
    #expect(check.takesFrontBack)
  }

  @Test(arguments: [false, true])
  internal func aUserSwitchIsAnEscapeThatCannotTakeTheFrontBack(sessionLocked: Bool) {
    let check = FrontCheck(.sessionResigned, lock: kBreakLock, sessionLocked: sessionLocked)
    #expect(check.escape == "session resigned: user switch or login window")
    #expect(!check.takesFrontBack)
  }

  /// The session can still read as locked when the unlock notification arrives.
  @Test(arguments: [false, true])
  internal func anUnlockTakesTheFrontBackWithoutAnEscape(sessionLocked: Bool) {
    let check = FrontCheck(.screenUnlocked, lock: kBreakLock, sessionLocked: sessionLocked)
    #expect(check.escape == nil)
    #expect(check.takesFrontBack)
  }

  @Test
  internal func pomodoroComingToTheFrontIsIgnored() {
    let event = FrontEvent.appActivated(bundleID: "local.pomodoro", isPomodoro: true)
    let check = FrontCheck(event, lock: kBreakLock, sessionLocked: false)
    #expect(check.escape == nil)
    #expect(!check.takesFrontBack)
  }

  @Test(arguments: [
    (FrontEvent.appActivated(bundleID: "com.apple.Safari", isPomodoro: false), true),
    (.resignedActive(frontmost: "com.apple.Safari"), true),
    (.inactiveAtTick(frontmost: "com.apple.Safari"), true),
    (.sessionResigned, false),
    (.screenUnlocked, true),
  ])
  internal func theStartLockTakesTheFrontBackButReportsNoEscape(event: FrontEvent, takesFrontBack: Bool) {
    let check = FrontCheck(event, lock: kStartLock, sessionLocked: false)
    #expect(check.escape == nil)
    #expect(check.takesFrontBack == takesFrontBack)
  }

  @Test(arguments: [
    FrontEvent.appActivated(bundleID: "com.apple.Safari", isPomodoro: false),
    .resignedActive(frontmost: "com.apple.Safari"),
    .inactiveAtTick(frontmost: "com.apple.Safari"),
    .sessionResigned,
    .screenUnlocked,
  ])
  internal func nothingCountsWhileNoLockShows(event: FrontEvent) {
    let check = FrontCheck(event, lock: nil, sessionLocked: false)
    #expect(check.escape == nil)
    #expect(!check.takesFrontBack)
  }
}

private let kBreakLock = lockScreen(breakLeft: .seconds(1))
private let kStartLock = lockScreen(breakLeft: nil)

private func lockScreen(breakLeft: Duration?) -> LockScreen {
  LockScreen(
    lines: [],
    breakLeft: breakLeft,
    checkInDue: false,
    review: nil,
    intentionDue: true,
    prefill: nil,
    extendsBreak: breakLeft != nil,
    extendTitle: nil
  )
}
