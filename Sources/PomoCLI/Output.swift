import Foundation
import PomodoroCore

enum Output {
  /// `--json` shapes: the status or settings object itself, `{"ok": true}`, or `{"error": "..."}`.
  static func json(_ response: DaemonResponse) -> String {
    switch response {
    case .status(let status): json(status)
    case .settings(let rules): json(rules)
    case .ok: json(["ok": true])
    case .failure(let error): json(["error": error.description])
    }
  }

  static func json(_ value: some Encodable) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
    return String(decoding: try! encoder.encode(value), as: UTF8.self)
  }

  static func text(_ response: DaemonResponse) -> String {
    switch response {
    case .status(let status): text(status)
    case .settings(let rules): Rules.settingNames.map { "\($0) = \(rules.value(of: $0)!)" }.joined(separator: "\n")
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
}
