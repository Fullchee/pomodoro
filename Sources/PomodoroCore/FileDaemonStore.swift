public import Foundation

/// Files in `/Library/Application Support/Pomodoro`, readable only by root.
public struct FileDaemonStore: Sendable {
  /// The folder that holds the files.
  public let directory: URL

  private var configURL: URL { directory.appending(path: "config.json") }
  private var timelineURL: URL { directory.appending(path: "timeline.json") }
  private var journalURL: URL { directory.appending(path: "journal.json") }
  private var passwordMarkerURL: URL { directory.appending(path: "password-set") }

  /// Whether the holder ever set a password.
  ///
  /// Written once the holder sets a password, so losing config.json can't pass for a fresh install.
  public var passwordWasSet: Bool { FileManager.default.fileExists(atPath: passwordMarkerURL.path) }

  /// Creates a store for files in the given folder.
  public init(directory: URL) {
    self.directory = directory
  }

  /// nil when the daemon has never saved one.
  public func loadConfig() throws -> DaemonConfig? {
    try load(configURL)
  }

  /// Records that a password was set.
  public func markPasswordSet() throws {
    try save(true, to: passwordMarkerURL)
  }

  /// Saves the config, readable only by root.
  public func save(_ config: DaemonConfig) throws {
    try save(config, to: configURL)
  }

  /// Loads the saved timeline, or nil when none is saved.
  public func loadTimeline() throws -> SavedTimeline? {
    try load(timelineURL)
  }

  /// Saves the timeline, readable only by root.
  public func save(_ timeline: SavedTimeline) throws {
    try save(timeline, to: timelineURL)
  }

  /// Loads the saved Journal state, or nil when none is saved.
  public func loadJournal() throws -> JournalSync? {
    try load(journalURL)
  }

  /// Saves the Journal state, readable only by root.
  public func save(_ journal: JournalSync) throws {
    try save(journal, to: journalURL)
  }

  private func load<Value: Decodable>(_ url: URL) throws -> Value? {
    guard FileManager.default.fileExists(atPath: url.path) else {
      return nil
    }
    return try JSONDecoder().decode(Value.self, from: Data(contentsOf: url))
  }

  private func save(_ value: some Encodable, to url: URL) throws {
    try JSONEncoder().encode(value).write(to: url, options: .atomic)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
  }
}
