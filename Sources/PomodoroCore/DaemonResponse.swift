/// Answers `pomodorod` sends back for each `DaemonRequest`.
public enum DaemonResponse: Codable, Equatable, Sendable {
  case context(PlanContext)
  case failure(DaemonError)
  case ok
  case settings(Rules, meetingPatterns: [String], busyAccounts: [String])
  case status(Status)
  /// Today's sections from the Journal and this Mac, by start time.
  case today([DaySection])
}
