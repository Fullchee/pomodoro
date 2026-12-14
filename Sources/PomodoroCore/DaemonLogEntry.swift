/// Everything the daemon logs.
public enum DaemonLogEntry: Equatable, Sendable {
  case alertsSet
  case busyAccountsSet([String])
  /// A section ran out during a call; the reading shows which apps held the mic.
  case callHeld(CallReading)
  case deliveryFailed(String)
  /// A Journal call that was refused for good (400) or answered 409; the data stays on the Mac.
  case journalRefused(String)
  case journalSet
  case meetingPatternsSet([String])
  case passwordSet
  case settingChanged(name: String, value: Int)
  case storeFailed(String)
  case tamper(Tamper)
  case timeline(TimelineEvent)
  case uninstallAuthorized
}
