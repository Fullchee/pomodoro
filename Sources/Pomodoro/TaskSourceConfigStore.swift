import Foundation

/// Where a task source keeps its encoded config: the login Keychain, or memory in tests.
@MainActor
internal protocol TaskSourceConfigStore {
  /// The saved config, or nil when there is none to read.
  func load() -> Data?
  /// Replaces the saved config, or removes it when nil.
  func save(_ config: Data?) throws
}
