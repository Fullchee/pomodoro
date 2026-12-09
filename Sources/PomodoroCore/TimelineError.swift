/// Why the timeline refused a change.
public enum TimelineError: Error, Equatable, Sendable {
  case emptyIntention
  case invalidPlan(PlanError)
  case notIdle
  case notOnBreak
  case notWorking
  case reviewNotDue
}
