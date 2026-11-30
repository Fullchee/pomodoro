import Foundation
import Synchronization
import Testing

@testable import PomoCLI
@testable import PomodoroCore

/// The CLI tests never tick, so the host is never checked.
internal struct StillHost: HostState {
  internal var wallClock: Date { Date(timeIntervalSince1970: 0) }
  internal var timeZone: String { "UTC" }
  internal var online: Bool { true }
  internal var userLoggedIn: Bool { true }

  internal func fileExists(_: String) -> Bool { true }
}
