/// Why the timeline refused a change.
public enum TimelineError: Error, Equatable, Sendable {
  case invalidPlan(PlanError)
  case notIdle
  case notWorking
}
