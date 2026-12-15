import Foundation

/// The daemon's root-owned config: the settings, the password hash, where alerts go and the Journal's token.
public struct DaemonConfig: Codable, Equatable, Sendable {
  /// The settings behind the settings password.
  public var rules = Rules()
  /// The settings password's hash, or nil before one is set.
  public var password: PasswordHash?
  /// Where the daemon sends alerts.
  public var alerts = AlertConfig()
  /// nil until the holder runs `pomo settings set-journal`; sync is off until then.
  public var journal: JournalConfig?
  /// A busy event whose title contains one of these, ignoring case, is a Held meeting; empty turns the hold off.
  public var meetingPatterns: [String] = []
  /// Only Mac Calendar events in these accounts count as busy, ignoring case; empty counts every calendar.
  public var busyAccounts: [String] = []

  /// Creates a config with default settings and no password.
  public init() {
    // Every property has a default.
  }

  /// A config saved before alerts, the Journal, Meeting patterns or Busy accounts existed still loads.
  ///
  /// An upgrade keeps the password hash.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    rules = try container.decode(Rules.self, forKey: .rules)
    password = try container.decodeIfPresent(PasswordHash.self, forKey: .password)
    alerts = try container.decodeIfPresent(AlertConfig.self, forKey: .alerts) ?? AlertConfig()
    journal = try container.decodeIfPresent(JournalConfig.self, forKey: .journal)
    meetingPatterns = try container.decodeIfPresent([String].self, forKey: .meetingPatterns) ?? []
    busyAccounts = try container.decodeIfPresent([String].self, forKey: .busyAccounts) ?? []
  }
}
