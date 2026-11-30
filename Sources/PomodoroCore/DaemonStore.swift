public import Foundation

/// The daemon's root-owned config: the settings, the password hash, where alerts go and the Journal's token.
public struct DaemonConfig: Codable, Equatable, Sendable {
  public var rules = Rules()
  public var password: PasswordHash?
  public var alerts = AlertConfig()
  /// nil until the holder runs `pomo settings set-journal`; sync is off until then.
  public var journal: JournalConfig?

  public init() {}

  /// A config saved before alerts or the Journal existed still loads, so an upgrade keeps the password hash.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    rules = try container.decode(Rules.self, forKey: .rules)
    password = try container.decodeIfPresent(PasswordHash.self, forKey: .password)
    alerts = try container.decodeIfPresent(AlertConfig.self, forKey: .alerts) ?? AlertConfig()
    journal = try container.decodeIfPresent(JournalConfig.self, forKey: .journal)
  }
}

/// The timeline as of the last change, so a daemon restart can't end a section or break.
/// Monotonic instants reset at boot, so the timeline only restores within the boot that saved it.
public struct SavedTimeline: Codable, Equatable, Sendable {
  public var bootSession: String
  public var totalSleepNanoseconds: Int64
  public var timeline: Timeline

  public init(bootSession: String, totalSleepNanoseconds: Int64, timeline: Timeline) {
    self.bootSession = bootSession
    self.totalSleepNanoseconds = totalSleepNanoseconds
    self.timeline = timeline
  }
}

/// Files in `/Library/Application Support/Pomodoro`, readable only by root.
public struct FileDaemonStore: Sendable {
  public let directory: URL

  public init(directory: URL) {
    self.directory = directory
  }

  private var configURL: URL { directory.appending(path: "config.json") }
  private var timelineURL: URL { directory.appending(path: "timeline.json") }
  private var journalURL: URL { directory.appending(path: "journal.json") }
  private var passwordMarkerURL: URL { directory.appending(path: "password-set") }

  /// Written once the holder sets a password, so losing config.json can't pass for a fresh install.
  public var passwordWasSet: Bool { FileManager.default.fileExists(atPath: passwordMarkerURL.path) }

  public func markPasswordSet() throws {
    try save(true, to: passwordMarkerURL)
  }

  /// nil when the daemon has never saved one.
  public func loadConfig() throws -> DaemonConfig? {
    try load(configURL)
  }

  public func save(_ config: DaemonConfig) throws {
    try save(config, to: configURL)
  }

  public func loadTimeline() throws -> SavedTimeline? {
    try load(timelineURL)
  }

  public func save(_ timeline: SavedTimeline) throws {
    try save(timeline, to: timelineURL)
  }

  public func loadJournal() throws -> JournalSync? {
    try load(journalURL)
  }

  public func save(_ journal: JournalSync) throws {
    try save(journal, to: journalURL)
  }

  private func load<Value: Decodable>(_ url: URL) throws -> Value? {
    guard FileManager.default.fileExists(atPath: url.path) else { return nil }
    return try JSONDecoder().decode(Value.self, from: Data(contentsOf: url))
  }

  private func save(_ value: some Encodable, to url: URL) throws {
    try JSONEncoder().encode(value).write(to: url, options: .atomic)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
  }
}

public enum BootSession {
  /// `kern.bootsessionuuid`: changes on every boot.
  public static func current() -> String {
    var size = 0
    // The first call reports the size; the second writes at most that many bytes into the buffer.
    unsafe sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0)
    var buffer = [CChar](repeating: 0, count: size)
    unsafe sysctlbyname("kern.bootsessionuuid", &buffer, &size, nil, 0)
    return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
  }
}
