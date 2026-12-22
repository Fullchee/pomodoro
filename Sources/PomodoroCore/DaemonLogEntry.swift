/// Everything the daemon logs.
public enum DaemonLogEntry: Equatable, Sendable {
  case alertsSet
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
