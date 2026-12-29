public import Foundation

/// A plain-text log of what the daemon did, one line per entry, readable without sudo.
///
/// It answers "what happened today?" with `cat`, unlike the unified log, which needs `log show` and a predicate.
public struct ActivityLog: Sendable {
  /// The log's file name in the daemon's folder.
  public static let fileName = "activity.log"

  private static let format = Date.ISO8601FormatStyle(timeZone: .current)

  private let url: URL

  /// Logs to the given file.
  public init(url: URL) {
    self.url = url
  }

  /// Intentions can hold line breaks, but each entry must stay on one line.
  private static func line(_ text: String, at date: Date) -> String {
    "\(date.formatted(format))  \(text.replacing("\n", with: " / "))\n"
  }

  private static func text(_ entry: DaemonLogEntry) -> String? {
    switch entry {
    case .deliveryFailed(let detail):
      "Alert not delivered: \(detail)."

    case .journalFailed(let detail):
      "Journal call didn't go through: \(detail)."

    case .journalRefused(let detail):
      "Journal refused: \(detail)."

    case .meetingPatternsSet(let patterns):
      "Meeting patterns set: \(patterns.isEmpty ? "none" : patterns.map { "\"\($0)\"" }.joined(separator: ", "))."

    case .settingChanged(let name, let value):
      "Setting \(name) = \(value)."

    case .storeFailed(let detail):
      "Store problem: \(detail)."

    case .tamper(let tamper):
      "Tamper \(tamper.trigger): \(tamper.summary)"

    case .timeline(let event):
      text(event)

    case .alertsSet, .journalSet, .passwordSet, .uninstallAuthorized:
      "Holder action: \(entry)."
    }
  }

  /// Nil for a plan's start and an Extension, which the section's own line already shows.
  private static func text(_ event: TimelineEvent) -> String? {
    switch event {
    case .autoStartReplaced(let label, _):
      "Plan replaced the auto-started section \"\(label)\"."

    case .breakStarted, .breakExtended, .breakEnded:
      breakText(event)

    case .callHoldEnded(let reason, let capReached, _):
      holdEndedText(reason, capReached: capReached)

    case .callHoldStarted(let label, let reason, let call, _):
      holdStartedText(label, reason: reason, call: call)

    case .intentionSet(let intention, _):
      "Intention set: \"\(intention)\"."

    case .planStarted, .extended:
      nil

    case .relabeled(let from, let to, _):
      "Section renamed from \"\(from)\" to \"\(to)\"."

    case .reviewed(let label, let review, _):
      "Did you do \"\(label)\"? \(review.title)."

    case .sectionStarted, .sectionExtended, .sectionEnded:
      sectionText(event)
    }
  }

  private static func sectionText(_ event: TimelineEvent) -> String? {
    switch event {
    case .sectionStarted(let label, let length, _, _):
      "Section \"\(label)\" started: \(length.minutes) min."

    case .sectionExtended(let label, let length, _):
      "Section \"\(label)\" extended to \(length.minutes) min."

    case .sectionEnded(let label, let outcome, _, _):
      "Section \"\(label)\" ended: \(outcome.title)."

    default:
      nil
    }
  }

  private static func breakText(_ event: TimelineEvent) -> String {
    switch event {
    case .breakStarted(let length, _):
      "Break started: \(Display.wholeMinutes(length)) min."

    case .breakExtended(let minutes, _):
      "Break extended by \(minutes) min."

    default:
      "Break ended."
    }
  }

  private static func holdStartedText(_ label: String, reason: HoldReason, call: CallReading?) -> String {
    let text = "Section \"\(label)\" ran out during \(reason == .call ? "a call" : "a Held meeting"); the break waits."
    return call.map { "\(text) Mic apps: \($0.micAppsText)." } ?? text
  }

  private static func holdEndedText(_ reason: HoldReason, capReached: Bool) -> String {
    switch reason {
    case .call:
      capReached ? "Call hold reached its cap." : "Call ended."

    case .meeting:
      capReached ? "Meeting hold reached its cap." : "Held meeting ended."
    }
  }

  /// Appends the entry's line, if it has one, creating the file on the first line.
  public func append(_ entry: DaemonLogEntry, at date: Date) throws {
    guard let text = Self.text(entry) else {
      return
    }
    let data = Data(Self.line(text, at: date).utf8)
    let manager = FileManager.default
    if !manager.fileExists(atPath: url.path) {
      // The daemon runs as root; 0o644 lets the logged-in user read it.
      manager.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o644])
    }
    let handle = try FileHandle(forWritingTo: url)
    defer { try? handle.close() }
    try handle.seekToEnd()
    try handle.write(contentsOf: data)
  }
}
