/// What the app shows for the last polled status: the menu bar and its menu, the badge, and what covers the screens.
///
/// `DaemonLink` makes one for any instant, counting down between polls.
public struct AppScreen: Equatable, Sendable {
  /// What covers the screens.
  public enum Content: Equatable, Sendable {
    /// The Break lock or the Start lock.
    case lock(LockScreen)
    /// The warning panel before a Break.
    case warning(remaining: Duration, rules: Rules)
    /// Nothing over the screens.
    case clear
  }

  private static let startLock = LockScreen(
    lines: ["Ready to work", "Your intention starts the session"],
    phase: nil,
    breakLeft: nil,
    nextSection: nil,
    checkInDue: false,
    review: nil,
    intentionDue: true,
    prefill: nil,
    extendsBreak: false,
    extendTitle: nil
  )
  private static let holdLine = "Your intention ends the break"

  /// The lock, the warning panel, or nothing.
  public let content: Content
  /// Minutes only, so it changes once a minute; empty when idle, which shows only the glyph.
  public let menuTitle: String
  /// Shut only while a Break locks the screens.
  public let glyph: MenuGlyph
  /// The running Work session's minutes left and label, or nil when none runs.
  public let badge: Badge?
  /// The menu's lines about the timer, top to bottom.
  public let menuItems: [MenuItem]
  /// Whether a Break holds the user now, so quitting is refused.
  public let enforcesBreak: Bool

  /// The lock to show, or nil when none covers the screens.
  public var lock: LockScreen? {
    guard case .lock(let lock) = content else {
      return nil
    }
    return lock
  }

  /// `daemonUnreachable` lifts a Break held past its time, since the daemon can't take the Intention that ends it.
  ///
  /// `extendPending` hides the extension, since a poll answered before it still shows the old Break.
  internal init(status: Status?, elapsed: Duration, daemonUnreachable: Bool, extendPending: Bool, rest: BreakRest) {
    let remaining = status?.remaining(after: elapsed)
    let holdsForIntention =
      !daemonUnreachable && remaining.map { status?.holdsForIntention(remaining: $0) == true } == true
    let phase = remaining == .zero && !holdsForIntention ? .idle : status?.phase ?? .idle
    let label = status?.section?.label
    menuTitle = Self.menuTitle(phase: phase, remaining: phase == .idle ? nil : remaining)
    glyph = MenuGlyph(phase: phase)
    badge = Self.badge(phase: phase, label: label, remaining: remaining, stopNote: status?.stopNote)
    enforcesBreak = phase == .onBreak
    let extendTitle =
      extendPending || phase == .idle || status?.canExtend != true
      ? nil : status.map { Self.extendTitle(left: $0.extensionsLeft) }
    menuItems = Self.menuItems(phase: phase, status: status, remaining: remaining, extendTitle: extendTitle)

    switch (phase, status, status?.section, remaining) {
    case (.onBreak, let status?, let section?, let remaining?):
      let breakPhase = BreakPhase(
        remaining: remaining, length: .minutes(section.breakMinutes), restStarted: rest.isStarted
      )
      let lines =
        breakPhase == .rest
        ? ["", Display.minutes(remaining), rest.suggestion, Display.bodyCheck]
        : [Self.breakHeading(section), Display.minutes(remaining), section.label]
      content = .lock(
        LockScreen(
          lines: holdsForIntention ? lines + [Self.holdLine] : lines,
          phase: breakPhase,
          breakLeft: remaining,
          nextSection: LockScreen.NextSection(after: status),
          checkInDue: breakPhase != .rest && status.checkInDue,
          review: breakPhase != .rest && status.reviewDue ? section.label : nil,
          intentionDue: breakPhase == .intention && status.intentionDue,
          prefill: status.nextLabel,
          extendsBreak: breakPhase == .intention,
          extendTitle: breakPhase == .intention ? extendTitle : nil
        )
      )

    case (.idle, let status?, _, _) where status.intentionDue && !daemonUnreachable:
      content = .lock(Self.startLock)

    case (.warning, let status?, _, let remaining?):
      content = .warning(remaining: remaining, rules: status.rules)

    default:
      content = .clear
    }
  }

  private static func breakHeading(_ section: SectionStatus) -> String {
    Display.breakHeading(
      breakMinutes: section.breakMinutes,
      workMinutes: section.workMinutes ?? section.minutes,
      lengthenedBy: section.breakLengthenedBy
    )
  }

  private static func extendTitle(left: Int) -> String {
    "Add \(Rules.extensionMinutes) min (\(left) left today)"
  }

  private static func menuTitle(phase: Phase, remaining: Duration?) -> String {
    guard let remaining else {
      return ""
    }
    switch phase {
    case .onBreak:
      return "Break \(Display.minutes(remaining))"

    case .callHold:
      return "Call \(Display.minutes(remaining))"

    case .meetingHold:
      return "Meeting \(Display.minutes(remaining))"

    case .idle, .working, .warning:
      return Display.minutes(remaining)
    }
  }

  private static func badge(phase: Phase, label: String?, remaining: Duration?, stopNote: String?) -> Badge? {
    switch (phase, label, remaining) {
    case (.working, let label?, let remaining?), (.warning, let label?, let remaining?),
      (.callHold, let label?, let remaining?), (.meetingHold, let label?, let remaining?):
      Badge(label: label, text: "\(Display.minutes(remaining)) · \(label)", stopNote: stopNote)

    default:
      nil
    }
  }
}
