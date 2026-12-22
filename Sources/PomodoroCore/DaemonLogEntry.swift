/// Everything the daemon logs.
public enum DaemonLogEntry: Equatable, Sendable {
  case alertsSet
  case deliveryFailed(String)
  /// A Journal call that got no answer or one worth retrying, or a Day timeline read that failed.
  case journalFailed(String)
  /// A Journal call that was refused for good (400), so it is never sent again.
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
