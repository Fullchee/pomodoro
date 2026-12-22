import Foundation

@testable import Pomodoro

/// Keeps the config in memory, or refuses to save it.
internal final class MemoryConfigStore: TaskSourceConfigStore {
  internal struct Full: Error, CustomStringConvertible {
    internal let description = "The store is full"
  }

  internal var saved: Data?
  internal var isFull = false

  internal func load() -> Data? { saved }

  internal func save(_ config: Data?) throws {
    if isFull { throw Full() }
    saved = config
  }

  deinit {
    // Holds only test values.
  }
}
