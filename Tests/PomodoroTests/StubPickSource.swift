@testable import Pomodoro

/// A list a test fills by hand, which records every search.
@MainActor
internal final class StubPickSource: PickSource {
  internal let name = "Todoist"
  internal var canSearch = false
  internal var lines: PickLines {
    didSet { onChange() }
  }
  internal var onChange: () -> Void = {
    // Replaced by the section that draws this source.
  }
  internal var searched: [String] = []

  internal init(_ lines: PickLines) {
    self.lines = lines
  }

  internal func search(_ text: String) {
    searched.append(text)
  }

  deinit {
    // Holds only test values.
  }
}
