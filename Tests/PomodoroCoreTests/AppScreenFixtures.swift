import PomodoroCore

private let kDraftMinutes = 20

private let kEditMinutes = 40

private let kPlan = Plan(
  task: "Spec",
  sections: [
    PlannedSection(label: "Draft", minutes: kDraftMinutes), PlannedSection(label: "Edit", minutes: kEditMinutes),
  ]
)

/// The two-section plan, read at `minutes` after it started: working until 20, then on the break after "Draft".
internal func draftPlanStatus(at minutes: Double) throws -> Status {
  var timeline = Timeline()
  _ = try timeline.start(kPlan, at: at(0))
  _ = timeline.catchUp(MacReading(now: at(minutes)))
  return Status(timeline, at: at(minutes))
}
