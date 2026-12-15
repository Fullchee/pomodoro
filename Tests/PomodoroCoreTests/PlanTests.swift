import Foundation
import PomodoroCore
import Testing

internal struct PlanTests {
  @Test
  internal func decodesThePomoPlanJSON() throws {
    let json = #"{"task": "Write spec", "sections": [{"label": "Outline", "minutes": 20}]}"#
    let plan = try JSONDecoder().decode(Plan.self, from: Data(json.utf8))
    #expect(plan == Plan(task: "Write spec", sections: [PlannedSection(label: "Outline", minutes: 20)]))
  }

  @Test(arguments: [10, 25, 45])
  internal func acceptsSectionsInsideTheCap(minutes: Int) throws {
    try Plan.single(label: "Code", minutes: minutes).validate()
  }

  @Test
  internal func rejectsAnEmptyPlan() {
    #expect(throws: PlanError.noSections) { try Plan(task: "x", sections: []).validate() }
  }

  @Test
  internal func rejectsASectionUnderTenMinutes() {
    let plan = Plan(task: "x", sections: [.init(label: "a", minutes: 20), .init(label: "b", minutes: 9)])
    #expect(throws: PlanError.sectionTooShort(index: 1, minutes: 9)) { try plan.validate() }
  }

  @Test
  internal func rejectsASectionOverTheFixedCap() {
    let plan = Plan.single(label: "Code", minutes: 46)
    #expect(throws: PlanError.sectionTooLong(index: 0, minutes: 46)) { try plan.validate() }
  }

  @Test
  internal func rejectsABlankLabel() {
    let plan = Plan(task: "x", sections: [.init(label: "  ", minutes: 20)])
    #expect(throws: PlanError.emptyLabel(index: 0)) { try plan.validate() }
  }

  @Test(arguments: ["", "   "])
  internal func aBlankSingleNeverStarts(label: String) {
    #expect(throws: PlanError.emptyLabel(index: 0)) { try Plan.single(label: label).validate() }
  }

  @Test
  internal func theStormOrRainCapNamesTheFirstLongSection() throws {
    let plan = Plan(
      task: "T",
      sections: [PlannedSection(label: "A", minutes: 25), PlannedSection(label: "B", minutes: 30)]
    )
    try plan.validate(maxMinutes: 30)
    #expect(throws: PlanError.overStormOrRainCap(index: 1, minutes: 30, cap: 25)) {
      try plan.validate(maxMinutes: 25)
    }
  }

  @Test
  internal func theFixedRulesComeBeforeTheStormOrRainCap() {
    let plan = Plan(task: "x", sections: [.init(label: "a", minutes: 30), .init(label: "b", minutes: 9)])
    #expect(throws: PlanError.sectionTooShort(index: 1, minutes: 9)) { try plan.validate(maxMinutes: 25) }
  }

  @Test
  internal func singleTrimsTheLabel() {
    #expect(Plan.single(label: " Email ", minutes: 15).sections == [PlannedSection(label: "Email", minutes: 15)])
  }

  @Test(arguments: [
    (PlanError.noSections, "A plan needs at least one section."),
    (.sectionTooShort(index: 0, minutes: 5), "Section 1 is 5 min; sections must be 10-45 min."),
    (.sectionTooLong(index: 2, minutes: 60), "Section 3 is 60 min; sections must be 10-45 min."),
    (.emptyLabel(index: 1), "Section 2 needs a label."),
    (
      .overStormOrRainCap(index: 0, minutes: 30, cap: 25),
      "Section 1 is 30 min; today's newest Check-in is Storm or Rain, so sections are at most 25 min."
    ),
  ])
  internal func errorsNameTheRule(error: PlanError, message: String) {
    #expect(error.description == message)
  }
}
