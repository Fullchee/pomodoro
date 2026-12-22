extension AppScreen {
  /// `phase` is the one on screen: a status read before its time ran out still names the old one.
  internal static func menuItems(
    phase: Phase, status: Status?, remaining: Duration?, extendTitle: String?
  ) -> [MenuItem] {
    var items: [MenuItem] = []
    if let line = status.flatMap({ Display.calendarLine($0.calendar) }) {
      items.append(MenuItem(line))
    }
    // A plan may also replace a Work session that auto-start just began.
    if phase == .idle || status?.canStartPlan == true {
      items.append(MenuItem("Start…", .start))
    }
    items += phaseItems(
      phase: phase, label: status?.section?.label ?? "", remaining: remaining ?? .zero, stopNote: status?.stopNote
    )
    if let extendTitle {
      items.append(MenuItem(extendTitle, .extend))
    }
    return items
  }

  private static func phaseItems(
    phase: Phase, label: String, remaining: Duration, stopNote: String?
  ) -> [MenuItem] {
    let left = Display.clock(remaining)
    switch phase {
    case .idle:
      return [MenuItem("Set intention for the next session…", .setIntention(seed: ""))]

    case .working, .warning:
      return workItems("\(label): \(left) left", label: label, stopNote: stopNote)

    case .callHold:
      return workItems("In a call: the break starts when it ends, or in \(left)", label: label, stopNote: stopNote)

    case .meetingHold:
      let countdown = "In a Held meeting: the break starts when it ends, or in \(left)"
      return workItems(countdown, label: label, stopNote: stopNote)

    case .onBreak:
      return [MenuItem("On break")]
    }
  }

  private static func workItems(_ countdown: String, label: String, stopNote: String?) -> [MenuItem] {
    [
      MenuItem(countdown),
      stopNote.map { MenuItem("Where I stopped: \($0)") },
      MenuItem("Change intention…", .setIntention(seed: label)),
      MenuItem("Done, start break now", .done),
    ]
    .compactMap(\.self)
  }
}
