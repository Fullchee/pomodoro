import Foundation
import PomodoroCore

enum Output {
  /// `--json` shapes: the status or settings object itself, `{"ok": true}`, or `{"error": "..."}`.
  static func json(_ response: DaemonResponse) -> String {
    switch response {
    case .status(let status): json(status)
    case .settings(let rules): json(rules)
    case .context(let context): json(context)
    case .ok: json(["ok": true])
    case .failure(let error): json(["error": error.description])
    }
  }

  static func json(_ value: some Encodable) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
    encoder.dateEncodingStrategy = .iso8601
    return String(decoding: try! encoder.encode(value), as: UTF8.self)
  }

  static func text(_ response: DaemonResponse) -> String {
    switch response {
    case .status(let status): text(status)
    case .settings(let rules): Rules.settingNames.map { "\($0) = \(rules.value(of: $0)!)" }.joined(separator: "\n")
    case .context(let context): text(context)
    case .ok: "OK"
    case .failure(let error): error.description
    }
  }

  static func text(_ status: Status) -> String {
    guard let section = status.section, let seconds = status.remainingSeconds else {
      return status.penaltyMinutes > 0 ? "Idle. Tamper penalty: next break +\(status.penaltyMinutes) min." : "Idle."
    }
    let left = Display.clock(.seconds(seconds))
    let place = "\(section.number) of \(section.count), task \(section.task)"
    switch status.phase {
    case .onBreak:
      let missed = section.outcome == .missed ? " Section ran out of time." : ""
      return "On break after \(section.label) (\(place)): \(left) left.\(missed)"
    case .callHold:
      return "\(section.label) ran out during a call (\(place)). The \(section.breakMinutes) min break starts when the call ends, or in \(left)."
    case .idle, .working, .warning:
      let auto = section.autoStarted ? " Auto-started." : ""
      return "Working on \(section.label) (\(place)): \(left) left. Then a \(section.breakMinutes) min break.\(auto)"
    }
  }

  static func text(_ context: PlanContext) -> String {
    // 24-hour Toronto time, the same in every locale, so agents read it reliably.
    let time = DateFormatter()
    time.locale = Locale(identifier: "en_US_POSIX")
    time.timeZone = JournalDay.timeZone
    time.dateFormat = "HH:mm"
    let busy =
      context.busy.isEmpty
      ? "none"
      : context.busy.map { "\(time.string(from: $0.start))-\(time.string(from: $0.end))" }.joined(separator: ", ")
    let calendar = context.calendar == .ok ? "" : " (calendar \(context.calendar.rawValue): plan as if there are no events)"
    let zone = context.checkInZone.map { "Today's newest Check-in: \($0.title)." } ?? "No Check-in from the lock screen today."
    let done = context.history.filter { $0.outcome != .missed }.count
    let planned = context.history.map(\.plannedMinutes).reduce(0, +)
    let actual = context.history.map(\.actualMinutes).reduce(0, +)
    return """
      \(text(context.status))
      Day \(context.day). Busy (Toronto): \(busy)\(calendar)
      \(zone) Sections: \(context.minSectionMinutes)-\(context.maxSectionMinutes) min, ending \(context.calendarGapMinutes) min before an event.
      Last 30 days: \(context.history.count) sections, \(done) on time, \(context.history.count - done) missed; \(planned) min planned, \(actual) min actual.
      """
  }
}
