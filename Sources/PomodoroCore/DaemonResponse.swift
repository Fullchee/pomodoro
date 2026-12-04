/// Answers `pomodorod` sends back for each `DaemonRequest`.
public enum DaemonResponse: Codable, Equatable, Sendable {
  case context(PlanContext)
  case failure(DaemonError)
  case ok
  case settings(Rules, meetingPatterns: [String])
  case status(Status)
}
