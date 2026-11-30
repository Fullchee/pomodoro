import Foundation
import PomodoroCore

internal enum CommandError: Error, CustomStringConvertible {
  case notAURL(String)
  case noTerminal
  case passwordsDiffer
  case unreadablePlan(String)

  internal var description: String {
    switch self {
    case .unreadablePlan(let detail):
      "Can't read the plan: \(detail)"

    case .noTerminal:
      "The settings password must be typed at a terminal."

    case .passwordsDiffer:
      "The new passwords don't match."

    case .notAURL(let text):
      "Not a URL: \(text)"
    }
  }
}
