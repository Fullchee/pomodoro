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
    items += phaseItems(phase: phase, label: status?.section?.label ?? "", remaining: remaining ?? .zero)
    if let extendTitle {
      items.append(MenuItem(extendTitle, .extend))
    }
    return items
  }

  private static func phaseItems(phase: Phase, label: String, remaining: Duration) -> [MenuItem] {
    let left = Display.clock(remaining)
    switch phase {
    case .idle:
      return [MenuItem("Set intention for the next session…", .setIntention(seed: ""))]

    case .working, .warning:
      return [MenuItem("\(label): \(left) left")] + workActions(label: label)

    case .callHold:
      return [MenuItem("In a call: the break starts when it ends, or in \(left)")] + workActions(label: label)

    case .meetingHold:
      return [MenuItem("In a Held meeting: the break starts when it ends, or in \(left)")] + workActions(label: label)

    case .onBreak:
      return [MenuItem("On break")]
    }
  }

  private static func workActions(label: String) -> [MenuItem] {
    [MenuItem("Change intention…", .setIntention(seed: label)), MenuItem("Done, start break now", .done)]
  }
}
