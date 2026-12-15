import Foundation

/// What the daemon owes the Journal, saved after each change so uploads survive restarts and time offline.
///
/// Instants are wall-clock: the Journal compares them across devices.
public struct JournalSync: Codable, Equatable, Sendable {
  internal struct CurrentPlan: Codable, Equatable, Sendable {
    internal var id: UUID
    internal var task: String
  }

  internal struct OpenSection: Codable, Equatable, Sendable {
    internal var clientID: UUID
    internal var planID: UUID
    internal var task: String
    internal var label: String
    internal var minutes: Int
    internal var breakMinutes: Int
    internal var startedAt: Date
  }

  internal struct ExtensionCount: Codable, Equatable, Sendable {
    internal var day: String
    internal var count: Int
  }

  internal struct LocalCheckIn: Codable, Equatable, Sendable {
    internal var at: Date
    internal var score: Int
  }

  /// How a call ended: sent, refused for good (400), or worth retrying.
  internal enum Result: Equatable, Sendable {
    case sent
    case rejected
    case retry
  }

  internal static let historyLength = TimeInterval(
    historyDays * TimeUnits.hoursPerDay * TimeUnits.minutesPerHour * TimeUnits.secondsPerMinute
  )
  /// Offline for days still fits; past this, the oldest wait is dropped.
  internal static let queueLimit = 2_000
  /// The Worker takes at most 500 sections and 500 events per upload.
  internal static let batchLimit = 500
  private static let historyDays = 30

  internal var plan: CurrentPlan?
  internal var open: OpenSection?
  internal var sections: [FinishedSection] = []
  internal var events: [JournalEvent] = []
  internal var claims: [NowClaim] = []
  internal var checkIns: [PendingCheckIn] = []
  /// Finished sections from the last 30 days, for `pomo context`.
  public private(set) var history: [FinishedSection] = []
  internal var newestCheckIn: LocalCheckIn?
  /// The last time the picker was answered or skipped.
  internal var lastCheckInPrompt: Date?
  /// Extensions on the newest Day one ran; nil in a file saved before extensions existed.
  internal var extensionsOnDay: ExtensionCount?
  /// The Stand-up note last queued, so an unchanged note goes up once.
  internal var loggedStandupNote: String?
  /// Optional so a save from before Day timeline edits still decodes.
  private var savedEdits: [SectionEdit]?  // swiftlint:disable:this discouraged_optional_collection

  /// Day timeline edits not yet sent, oldest first, at most one per section.
  internal private(set) var edits: [SectionEdit] {
    get { savedEdits ?? [] }
    set { savedEdits = newValue }
  }

  /// Creates an empty sync state.
  public init() {
    // Every property starts empty.
  }

  private static func capped<Item>(_ items: [Item]) -> [Item] {
    Array(items.suffix(queueLimit))
  }

  /// A new plan gets its own id; its sections share it.
  internal mutating func planStarted(task: String) {
    plan = CurrentPlan(id: UUID(), task: task)
  }

  internal mutating func sectionStarted(label: String, minutes: Int, breakMinutes: Int, autoStarted: Bool, at: Date) {
    let current = plan ?? CurrentPlan(id: UUID(), task: label)
    plan = current
    let section = OpenSection(
      clientID: UUID(),
      planID: current.id,
      task: current.task,
      label: label,
      minutes: minutes,
      breakMinutes: breakMinutes,
      startedAt: at
    )
    open = section
    let takeoverWindow = Double(Rules.autoStartTakeoverMinutes * TimeUnits.secondsPerMinute)
    let sendAfter = autoStarted ? at.addingTimeInterval(takeoverWindow) : nil
    queue(claim(section, endedAt: nil, sendAfter: sendAfter))
  }

  /// The section goes up as finished, and the shared timeline hears when it ended.
  internal mutating func sectionEnded(outcome: SectionOutcome, at: Date) {
    guard let section = open else {
      return
    }
    open = nil
    let finished = FinishedSection(
      clientID: section.clientID,
      planID: section.planID,
      task: section.task,
      label: section.label,
      plannedMinutes: section.minutes,
      startedAt: section.startedAt,
      endedAt: max(at, section.startedAt),
      outcome: outcome
    )
    sections = Self.capped(sections + [finished])
    history = (history + [finished]).filter { at.timeIntervalSince($0.startedAt) <= Self.historyLength }
    queue(claim(section, endedAt: finished.endedAt, sendAfter: nil))
    if outcome == .rested { log("rested", detail: section.label, at: at) }
  }

  /// The section goes up under the label it ends with.
  internal mutating func relabelOpenSection(_ label: String) {
    guard let section = open else {
      return
    }
    open?.label = label
    for index in claims.indices where claims[index].clientID == section.clientID {
      claims[index].label = label
    }
  }

  /// A plan took over an auto-started section: that section never happened, and its claim never went out.
  internal mutating func openSectionReplaced(at: Date) {
    guard let section = open else {
      return
    }
    open = nil
    claims.removeAll { $0.clientID == section.clientID }
    log("auto-start-replaced", detail: section.label, at: at)
  }

  /// A new boot restarts the timeline idle, so a section open in the last boot can't end.
  internal mutating func forgetOpenSection() {
    open = nil
    plan = nil
  }

  internal mutating func log(_ type: String, detail: String, at: Date) {
    events = Self.capped(events + [JournalEvent(clientID: UUID(), at: at, type: type, detail: detail)])
  }

  /// Queues the note as a `standup-note` event when it changed since the last one; a blank note stays local.
  internal mutating func standupNote(_ text: String, at: Date) {
    let note = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !note.isEmpty, note != loggedStandupNote else {
      return
    }
    loggedStandupNote = note
    log("standup-note", detail: note, at: at)
  }

  /// A section saved on the Day timeline: this Mac's copies change with it, and the Journal hears on the next pass.
  internal mutating func save(_ section: DaySection) {
    let own = (history + sections).first { $0.clientID.wireID == section.clientID }
    history = history.map { $0.clientID.wireID == section.clientID ? $0.edited(section) : $0 }
    sections = sections.map { $0.clientID.wireID == section.clientID ? $0.edited(section) : $0 }
    queue(.saved(section, planID: own?.planID))
  }

  /// A section deleted on the Day timeline; one not yet uploaded never goes up.
  internal mutating func delete(clientID: String) {
    history.removeAll { $0.clientID.wireID == clientID }
    sections.removeAll { $0.clientID.wireID == clientID }
    queue(.deleted(clientID: clientID))
  }

  /// The picker shows at most once per interval, answered or skipped.
  internal func checkInDue(at now: Date, intervalHours: Int) -> Bool {
    guard let last = lastCheckInPrompt else {
      return true
    }
    let interval = Double(intervalHours * TimeUnits.minutesPerHour * TimeUnits.secondsPerMinute)
    return now.timeIntervalSince(last) >= interval || now < last
  }

  internal mutating func checkIn(score: Int, doing: String, at: Date) {
    lastCheckInPrompt = at
    newestCheckIn = LocalCheckIn(at: at, score: score)
    checkIns = Self.capped(checkIns + [PendingCheckIn(clientID: UUID(), score: score, doing: doing, at: at)])
  }

  internal mutating func skipCheckIn(at: Date) {
    lastCheckInPrompt = at
  }

  /// Extensions run on that Day.
  ///
  /// A Day before the newest counted one has none left, so moving the clock back can't reset the count.
  internal func extensions(on day: String) -> Int {
    guard let extensionsOnDay, extensionsOnDay.day >= day else {
      return 0
    }
    return extensionsOnDay.day == day ? extensionsOnDay.count : Rules.extensionsPerDay
  }

  /// Counts toward the daily limit and goes up as an `extended` event.
  internal mutating func extended(label: String, at: Date) {
    let today = JournalDay.of(at)
    extensionsOnDay = ExtensionCount(day: today, count: extensions(on: today) + 1)
    log("extended", detail: "\(label) +\(Rules.extensionMinutes) min", at: at)
  }

  /// The open section runs longer, so the shared timeline hears its new length.
  internal mutating func openSectionExtended(minutes: Int, breakMinutes: Int) {
    guard var section = open else {
      return
    }
    section.minutes = minutes
    section.breakMinutes = breakMinutes
    open = section
    queue(claim(section, endedAt: nil, sendAfter: nil))
  }

  /// The zone of the newest Check-in this Mac took on that Day.
  internal func zone(on day: String) -> CheckInZone? {
    guard let newest = newestCheckIn, JournalDay.of(newest.at) == day else {
      return nil
    }
    return CheckInZone(score: newest.score)
  }

  /// Every call due now, oldest first.
  ///
  /// Claims wait for `sendAfter`.
  internal func due(at now: Date) -> [JournalCall] {
    var calls: [JournalCall] = []
    let ready = claims.filter { ($0.sendAfter ?? now) <= now }
    calls += ready.map(JournalCall.claim)
    if !sections.isEmpty || !events.isEmpty {
      calls.append(
        .upload(sections: Array(sections.prefix(Self.batchLimit)), events: Array(events.prefix(Self.batchLimit)))
      )
    }
    calls += checkIns.map(JournalCall.checkIn)
    if !edits.isEmpty {
      calls.append(.edits(Array(edits.prefix(Self.batchLimit))))
    }
    return calls
  }

  /// Drops what went through or was refused for good; keeps the rest for the next pass.
  internal mutating func finished(_ call: JournalCall, _ result: Result) {
    guard result != .retry else {
      return
    }
    switch call {
    case .claim(let claim):
      claims.removeAll { $0 == claim }

    case .upload(let sent, let sentEvents):
      let sectionIDs = Set(sent.map(\.clientID))
      let eventIDs = Set(sentEvents.map(\.clientID))
      sections.removeAll { sectionIDs.contains($0.clientID) }
      events.removeAll { eventIDs.contains($0.clientID) }

    case .checkIn(let checkIn):
      checkIns.removeAll { $0.clientID == checkIn.clientID }

    case .edits(let sent):
      // An edit changed again while this one was out stays for the next pass.
      edits.removeAll(where: sent.contains)

    case .day:
      break
    }
  }

  private func claim(_ section: OpenSection, endedAt: Date?, sendAfter: Date?) -> NowClaim {
    NowClaim(
      clientID: section.clientID,
      label: section.label,
      plannedMinutes: section.minutes,
      breakMinutes: section.breakMinutes,
      startedAt: section.startedAt,
      endedAt: endedAt,
      sendAfter: sendAfter
    )
  }

  /// The latest edit of a section replaces one still waiting, and goes to the back so edits stay in order.
  private mutating func queue(_ edit: SectionEdit) {
    edits = Self.capped(edits.filter { $0.clientID != edit.clientID } + [edit])
  }

  /// A newer claim for the same section replaces one still waiting: the server only needs the latest.
  private mutating func queue(_ claim: NowClaim) {
    if let index = claims.firstIndex(where: { $0.clientID == claim.clientID }) {
      claims[index] = claim
    } else {
      claims = Self.capped(claims + [claim])
    }
  }
}
