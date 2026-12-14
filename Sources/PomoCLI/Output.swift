import Foundation
import PomodoroCore

internal enum Output {
  /// `--json` shapes: the status or settings object itself, `{"ok": true}`, or `{"error": "..."}`.
  internal static func json(_ response: DaemonResponse) -> String {
    switch response {
    case .status(let status):
      json(status)

    case .settings(let rules, let patterns, let accounts):
      json(SettingsJSON(rules: rules, meetingPatterns: patterns, busyAccounts: accounts))

    case .context(let context):
      json(context)

    case .today(let sections):
      json(sections)

    case .ok:
      json(["ok": true])

    case .failure(let error):
      json(["error": error.description])
    }
  }

  internal static func json(_ value: some Encodable) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
    encoder.dateEncodingStrategy = .iso8601
    // Every response type is plain Codable data, and JSONEncoder writes UTF-8.
    guard let data = try? encoder.encode(value), let text = String(bytes: data, encoding: .utf8) else {
      preconditionFailure("encoding a response can't fail")
    }
    return text
  }

  internal static func text(_ response: DaemonResponse) -> String {
    switch response {
    case .status(let status):
      text(status)

    case .settings(let rules, let patterns, let accounts):
      (Rules.settingNames.map { name in
        guard let value = rules.value(of: name) else {
          preconditionFailure("settingNames lists only names value(of:) knows")
        }
        return "\(name) = \(value)"
      } + ["meetingPatterns = \(quotedList(patterns))", "busyAccounts = \(quotedList(accounts))"])
      .joined(separator: "\n")

    case .context(let context):
      text(context)

    case .today(let sections):
      sections.map { "\(Agenda.clock($0.startedAt)) \($0.label): \($0.actualMinutes) min, \($0.outcome.rawValue)" }
        .joined(separator: "\n")

    case .ok:
      "OK"

    case .failure(let error):
      error.description
    }
  }

  internal static func text(_ status: Status) -> String {
    [timelineText(status), Display.calendarLine(status.calendar), meetingHoldLine(status.meetingHoldToday)]
      .compactMap(\.self).joined(separator: "\n")
  }

  private static func meetingHoldLine(_ today: MeetingHoldToday) -> String? {
    switch today {
    case .off:
      nil

    case .unused:
      "Meeting hold: unused today."

    case .used:
      "Meeting hold: used today."
    }
  }

  private static func quotedList(_ patterns: [String]) -> String {
    patterns.isEmpty ? "none" : patterns.map { "\"\($0)\"" }.joined(separator: ", ")
  }

  private static func timelineText(_ status: Status) -> String {
    guard let section = status.section, let seconds = status.remainingSeconds else {
      return "Idle."
    }
    let left = Display.clock(.seconds(seconds))
    let place = "\(section.number) of \(section.count), task \(section.task)"
    switch status.phase {
    case .onBreak where status.holdsForIntention(remaining: .seconds(seconds)):
      return "On break after \(section.label) (\(place)): time is up. The lock waits for your next intention."

    case .onBreak:
      let missed = section.outcome == .missed ? " Section ran out of time." : ""
      return "On break after \(section.label) (\(place)): \(left) left.\(missed)"

    case .callHold:
      return "\(section.label) ran out during a call (\(place)). "
        + "The \(section.breakMinutes) min break starts when the call ends, or in \(left)."

    case .meetingHold:
      return "\(section.label) ran out during a Held meeting (\(place)). "
        + "The \(section.breakMinutes) min break starts when the meeting ends, or in \(left)."

    case .idle, .working, .warning:
      let auto = section.autoStarted ? " Auto-started." : ""
      return "Working on \(section.label) (\(place)): \(left) left. Then a \(section.breakMinutes) min break.\(auto)"
    }
  }

  internal static func text(_ context: PlanContext) -> String {
    // 24-hour Toronto time, the same in every locale, so agents read it reliably.
    let time = DateFormatter()
    time.locale = Locale(identifier: "en_US_POSIX")
    time.timeZone = JournalDay.timeZone
    time.dateFormat = "HH:mm"
    let busy =
      context.busy.isEmpty
      ? "none"
      : context.busy.map { "\(time.string(from: $0.start))-\(time.string(from: $0.end))" }.joined(separator: ", ")
    let calendar =
      context.calendar == .ok ? "" : " (calendar \(context.calendar.rawValue): plan as if there are no events)"
    let zone =
      context.checkInZone.map { "Today's newest Check-in: \($0.title)." } ?? "No Check-in from the lock screen today."
    let done = context.history.filter { $0.outcome != .missed }.count
    let planned = context.history.map(\.plannedMinutes).reduce(0, +)
    let actual = context.history.map(\.actualMinutes).reduce(0, +)
    let held =
      context.meetingPatterns.isEmpty
      ? "" : "Held meetings: titles containing \(quotedList(context.meetingPatterns)).\n"
    return """
      \(text(context.status))
      Day \(context.day). Busy (Toronto): \(busy)\(calendar)
      \(held)\(zone) Sections: \(context.minSectionMinutes)-\(context.maxSectionMinutes) min, \
      each break ending \(context.calendarGapMinutes) min before an event.
      Last 30 days: \(context.history.count) sections, \(done) on time, \(context.history.count - done) missed; \
      \(planned) min planned, \(actual) min actual.
      """
  }
}
