import Foundation

/// One HTTP call to the Journal Worker.
internal enum JournalCall: Equatable, Sendable {
  case busy(day: String)
  case checkIn(PendingCheckIn)
  case claim(NowClaim)
  /// Every device's sections on one Day, for the Break lock's Day timeline.
  case day(String)
  /// Day timeline edits: saved and deleted sections.
  case edits([SectionEdit])
  case upload(sections: [FinishedSection], events: [JournalEvent])

  /// The Worker caps labels at 200 and details at 2000 characters.
  internal static let maxLabel = 200
  internal static let maxDetail = 2_000
  /// The Worker's break range; a break restored from a pre-0.2 save can pass it, since its length was a setting.
  internal static let breakMinutes = 1...60

  internal static func encode(_ value: some Encodable) -> Data {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = .sortedKeys
    do {
      return try encoder.encode(value)
    } catch {
      preconditionFailure("Every body is plain strings, numbers and dates, so encoding can't fail: \(error)")
    }
  }

  internal static func decodeBusy(_ data: Data, day: String) -> BusyTimes? {
    guard let answer = try? journalDecoder().decode(BusyAnswer.self, from: data),
      let source = BusyTimes.Source(rawValue: answer.status), ![.unknown, .notSetUp].contains(source)
    else { return nil }
    return BusyTimes(day: day, source: source, busy: answer.busy)
  }

  /// nil when the answer is unreadable or for another Day.
  internal static func decodeDay(_ data: Data, day: String) -> DayAnswer? {
    guard let answer = try? journalDecoder().decode(DayAnswer.self, from: data), answer.day == day else {
      return nil
    }
    return answer
  }

  /// The Worker answers with `toISOString()`, which has milliseconds `.iso8601` can't read.
  private static func journalDecoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { decoder in
      let text = try decoder.singleValueContainer().decode(String.self)
      let format = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
      guard let date = (try? format.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text)) else {
        throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "not ISO 8601"))
      }
      return date
    }
    return decoder
  }

  internal static func clip(_ text: String, _ limit: Int) -> String {
    String(text.prefix(limit))
  }

  /// The Worker accepts only done and missed; a rested section ended before the lock, so it counts as done
  /// and a `rested` event records how.
  internal static func wireOutcome(_ outcome: SectionOutcome) -> String {
    switch outcome {
    case .done, .rested:
      "done"

    case .missed:
      "missed"
    }
  }

  internal func request(_ config: JournalConfig) -> URLRequest {
    switch self {
    case .upload(let sections, let events):
      let body = UploadBody(
        device: config.device,
        sections: sections.map(WireSection.init),
        events: events.map(WireEvent.init)
      )
      return config.request("POST", "api/pomodoro/mac", query: [], body: Self.encode(body))

    case .claim(let claim):
      let body = WireClaim(claim, device: config.device)
      return config.request("POST", "api/pomodoro/now/mac", query: [], body: Self.encode(body))

    case .checkIn(let checkIn):
      let body = WireCheckIn(
        score: checkIn.score,
        doing: Self.clip(checkIn.doing, Self.maxLabel),
        clientId: checkIn.clientID.wireID
      )
      return config.request("POST", "api/check-ins/mac", query: [], body: Self.encode(body))

    case .edits(let edits):
      let body = WireEdits(edits, device: config.device)
      return config.request("POST", "api/pomodoro/sections/mac", query: [], body: Self.encode(body))

    case .busy(let day):
      return config.request("GET", "api/plan/busy/mac", query: [URLQueryItem(name: "day", value: day)], body: nil)

    case .day(let day):
      return config.request("GET", "api/pomodoro/day/mac", query: [URLQueryItem(name: "day", value: day)], body: nil)
    }
  }
}
