import Foundation

/// Where the daemon syncs: the Journal Worker and the Macs' Access service token. Kept in the root-owned config.
public struct JournalConfig: Codable, Equatable, Sendable {
  public static let defaultDevice = "mac"
  public static let maxDeviceLength = 40

  public var baseURL: URL
  /// Names this Mac in the Journal, such as `mac` or `work-mac`.
  public var device: String
  /// `CF-Access-Client-Id` of the Access service token.
  public var clientID: String
  /// `CF-Access-Client-Secret` of the Access service token.
  public var clientSecret: String

  public init(baseURL: URL, device: String = defaultDevice, clientID: String, clientSecret: String) {
    self.baseURL = baseURL
    self.device = device
    self.clientID = clientID
    self.clientSecret = clientSecret
  }

  /// The token is a secret, so only https is accepted. The device name matches the Worker's `DEVICE_NAME`.
  public func validate() throws(DaemonError) {
    guard baseURL.scheme == "https", baseURL.host() != nil else {
      throw .invalidJournal("The Journal URL must be https: \(baseURL.absoluteString)")
    }
    guard Self.isDeviceName(device) else {
      throw .invalidJournal("The device name must be 1-40 lowercase letters, digits or dashes, starting with a letter or digit.")
    }
    guard !clientID.isEmpty, !clientSecret.isEmpty else {
      throw .invalidJournal("The Access service token needs both the client id and the secret.")
    }
  }

  static func isDeviceName(_ name: String) -> Bool {
    let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-")
    guard let first = name.first, first != "-", name.count <= maxDeviceLength else { return false }
    return name.allSatisfy(allowed.contains)
  }

  func request(_ method: String, _ path: String, query: [URLQueryItem] = [], body: Data? = nil) -> URLRequest {
    var url = baseURL.appending(path: path)
    if !query.isEmpty { url.append(queryItems: query) }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.httpBody = body
    request.setValue(clientID, forHTTPHeaderField: "CF-Access-Client-Id")
    request.setValue(clientSecret, forHTTPHeaderField: "CF-Access-Client-Secret")
    if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
    return request
  }
}

/// The Storm to Sun scale. The Journal derives the zone from the 1-8 score the same way.
public enum CheckInZone: String, Codable, CaseIterable, Equatable, Sendable {
  case storm, rain, cloud, sun

  public static let scores = 1...8

  public init?(score: Int) {
    guard Self.scores.contains(score) else { return nil }
    self = Self.allCases[(score - 1) / 2]
  }

  public var title: String { rawValue.capitalized }

  /// Storm and Rain cap sections at the Storm or Rain cap.
  public var capsSections: Bool { self == .storm || self == .rain }
}

/// The Journal's Day runs midnight to midnight in Toronto.
public enum JournalDay {
  public static let timeZone = TimeZone(identifier: "America/Toronto")!

  public static func of(_ date: Date) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let parts = calendar.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
  }
}

/// A Section that ended, kept until uploaded and for 30 days of `pomo context` history.
public struct FinishedSection: Codable, Equatable, Sendable {
  public var clientID: UUID
  public var planID: UUID
  public var task: String
  public var label: String
  public var plannedMinutes: Int
  public var startedAt: Date
  public var endedAt: Date
  public var outcome: SectionOutcome

  public var actualMinutes: Int { Int((endedAt.timeIntervalSince(startedAt) / 60).rounded()) }
}

/// A timeline or tamper event for the Journal, such as `break`, `call-hold` or `tamper-app-killed`.
public struct JournalEvent: Codable, Equatable, Sendable {
  public var clientID: UUID
  public var at: Date
  public var type: String
  public var detail: String
}

/// This Mac's claim on the shared timeline, sent at the start and again with `endedAt` at the end.
public struct NowClaim: Codable, Equatable, Sendable {
  public var clientID: UUID
  public var label: String
  public var plannedMinutes: Int
  public var breakMinutes: Int
  public var startedAt: Date
  public var endedAt: Date?
  /// An auto-started section can still be replaced, so its claim waits out the takeover window.
  public var sendAfter: Date?
}

/// A lock-screen Check-in waiting to upload.
public struct PendingCheckIn: Codable, Equatable, Sendable {
  public var clientID: UUID
  public var score: Int
  public var doing: String
  public var at: Date
}

public struct BusyInterval: Codable, Equatable, Sendable {
  public var start: Date
  public var end: Date

  public init(start: Date, end: Date) {
    self.start = start
    self.end = end
  }
}

/// Calendar busy times for one Toronto Day, as `GET /api/plan/busy/mac` answered.
public struct BusyTimes: Codable, Equatable, Sendable {
  public enum Source: String, Codable, Equatable, Sendable {
    case ok
    case notConnected = "not-connected"
    case unreachable
    /// Never fetched, or the Journal isn't set up.
    case unknown
  }

  public var day: String
  public var source: Source
  public var busy: [BusyInterval]

  public init(day: String, source: Source, busy: [BusyInterval] = []) {
    self.day = day
    self.source = source
    self.busy = busy
  }

  /// The minutes an auto-started section may run now, or nil when it may not start.
  /// With no busy times for today, the offline default holds: no event, the full base length.
  public func autoStartMinutes(at now: Date, base: Int, gapMinutes: Int) -> Int? {
    guard day == JournalDay.of(now) else { return base }
    if busy.contains(where: { $0.start <= now && now < $0.end }) { return nil }
    guard let next = busy.map(\.start).filter({ $0 > now }).min() else { return base }
    let free = Int(next.timeIntervalSince(now) / 60) - gapMinutes
    guard free >= Rules.sectionMinutes.lowerBound else { return nil }
    return min(base, free)
  }
}

/// One HTTP call to the Journal Worker.
enum JournalCall: Equatable, Sendable {
  case upload(sections: [FinishedSection], events: [JournalEvent])
  case claim(NowClaim)
  case checkIn(PendingCheckIn)
  case busy(day: String)

  /// The Worker caps labels at 200 and details at 2000 characters.
  static let maxLabel = 200
  static let maxDetail = 2000
  /// The Worker's break range; a long break setting plus the full penalty can pass it.
  static let breakMinutes = 1...60

  func request(_ config: JournalConfig) -> URLRequest {
    switch self {
    case .upload(let sections, let events):
      let body = UploadBody(
        device: config.device, sections: sections.map(WireSection.init), events: events.map(WireEvent.init))
      return config.request("POST", "api/pomodoro/mac", body: Self.encode(body))
    case .claim(let claim):
      return config.request("POST", "api/pomodoro/now/mac", body: Self.encode(WireClaim(claim, device: config.device)))
    case .checkIn(let checkIn):
      let body = WireCheckIn(score: checkIn.score, doing: Self.clip(checkIn.doing, Self.maxLabel), clientId: wire(checkIn.clientID))
      return config.request("POST", "api/check-ins/mac", body: Self.encode(body))
    case .busy(let day):
      return config.request("GET", "api/plan/busy/mac", query: [URLQueryItem(name: "day", value: day)])
    }
  }

  static func encode(_ value: some Encodable) -> Data {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = .sortedKeys
    // Every body is plain strings, numbers and dates, so encoding can't fail.
    return try! encoder.encode(value)
  }

  /// The Worker answers with `toISOString()`, which has milliseconds `.iso8601` can't read.
  static func decodeBusy(_ data: Data, day: String) -> BusyTimes? {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { decoder in
      let text = try decoder.singleValueContainer().decode(String.self)
      let format = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
      guard let date = (try? format.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text)) else {
        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "not ISO 8601"))
      }
      return date
    }
    guard let answer = try? decoder.decode(BusyAnswer.self, from: data),
      let source = BusyTimes.Source(rawValue: answer.status), source != .unknown
    else { return nil }
    return BusyTimes(day: day, source: source, busy: answer.busy ?? [])
  }

  static func clip(_ text: String, _ limit: Int) -> String {
    String(text.prefix(limit))
  }

  /// The Worker accepts only done and missed; a rested section ended before the lock, so it counts as done
  /// and a `rested` event records how.
  static func wireOutcome(_ outcome: SectionOutcome) -> String {
    switch outcome {
    case .done, .rested: "done"
    case .missed: "missed"
    }
  }
}

private func wire(_ id: UUID) -> String {
  id.uuidString.lowercased()
}

private struct UploadBody: Encodable {
  var device: String
  var sections: [WireSection]
  var events: [WireEvent]
}

private struct WireSection: Encodable {
  var clientId: String
  var focusPlanId: String
  var task: String
  var label: String
  var plannedMinutes: Int
  var startedAt: Date
  var endedAt: Date
  var outcome: String

  init(_ section: FinishedSection) {
    clientId = wire(section.clientID)
    focusPlanId = wire(section.planID)
    task = JournalCall.clip(section.task, JournalCall.maxLabel)
    label = JournalCall.clip(section.label, JournalCall.maxLabel)
    plannedMinutes = section.plannedMinutes
    startedAt = section.startedAt
    endedAt = section.endedAt
    outcome = JournalCall.wireOutcome(section.outcome)
  }
}

private struct WireEvent: Encodable {
  var clientId: String
  var at: Date
  var type: String
  var detail: String

  init(_ event: JournalEvent) {
    clientId = wire(event.clientID)
    at = event.at
    type = event.type
    detail = JournalCall.clip(event.detail, JournalCall.maxDetail)
  }
}

private struct WireClaim: Encodable {
  var clientId: String
  var device: String
  var label: String
  var plannedMinutes: Int
  var breakMinutes: Int
  var startedAt: Date
  var endedAt: Date?

  init(_ claim: NowClaim, device: String) {
    clientId = wire(claim.clientID)
    self.device = device
    label = JournalCall.clip(claim.label, JournalCall.maxLabel)
    plannedMinutes = claim.plannedMinutes
    breakMinutes = min(max(claim.breakMinutes, JournalCall.breakMinutes.lowerBound), JournalCall.breakMinutes.upperBound)
    startedAt = claim.startedAt
    endedAt = claim.endedAt
  }

  /// `endedAt` goes out as null rather than missing, matching the contract.
  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(clientId, forKey: .clientId)
    try container.encode(device, forKey: .device)
    try container.encode(label, forKey: .label)
    try container.encode(plannedMinutes, forKey: .plannedMinutes)
    try container.encode(breakMinutes, forKey: .breakMinutes)
    try container.encode(startedAt, forKey: .startedAt)
    try container.encode(endedAt, forKey: .endedAt)
  }

  private enum CodingKeys: String, CodingKey {
    case clientId, device, label, plannedMinutes, breakMinutes, startedAt, endedAt
  }
}

private struct WireCheckIn: Encodable {
  var score: Int
  var doing: String
  var clientId: String
}

private struct BusyAnswer: Decodable {
  var status: String
  var busy: [BusyInterval]?
}
