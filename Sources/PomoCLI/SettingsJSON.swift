import PomodoroCore

/// `pomo settings --json`: the settings object with the Meeting patterns and Busy accounts beside them, so the shape
/// stays flat.
internal struct SettingsJSON: Encodable {
  private enum CodingKeys: String, CodingKey {
    case meetingPatterns
    case busyAccounts
  }

  internal var rules: Rules
  internal var meetingPatterns: [String]
  internal var busyAccounts: [String]

  internal func encode(to encoder: any Encoder) throws {
    try rules.encode(to: encoder)
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(meetingPatterns, forKey: .meetingPatterns)
    try container.encode(busyAccounts, forKey: .busyAccounts)
  }
}
