import Foundation
import Testing

@testable import PomodoroCore

internal struct JournalConfigTests {
  @Test
  internal func aFullHTTPSConfigIsValid() throws {
    try kJournalConfig.validate()
  }

  @Test
  internal func onlyHTTPS() {
    var config = kJournalConfig
    config.baseURL = URL(string: "http://journal.example.dev")!
    #expect(throws: DaemonError.invalidJournal("The Journal URL must be https: http://journal.example.dev")) {
      try config.validate()
    }
  }

  @Test(arguments: ["mac", "work-mac", "m2", String(repeating: "a", count: 40)])
  internal func acceptsDeviceNames(name: String) {
    #expect(JournalConfig.isDeviceName(name))
  }

  @Test(arguments: ["", "-mac", "Mac", "my mac", "mac_2", String(repeating: "a", count: 41)])
  internal func refusesDeviceNames(name: String) throws {
    #expect(!JournalConfig.isDeviceName(name))
    var config = kJournalConfig
    config.device = name
    #expect(throws: DaemonError.self) { try config.validate() }
  }

  @Test(arguments: [("", "shh"), ("id", "")])
  internal func needsTheWholeToken(id: String, secret: String) {
    var config = kJournalConfig
    config.clientID = id
    config.clientSecret = secret
    #expect(throws: DaemonError.invalidJournal("The Access service token needs both the client id and the secret.")) {
      try config.validate()
    }
  }

  @Test
  internal func requestsCarryTheServiceToken() {
    let request = kJournalConfig.request(
      "GET",
      "api/plan/busy/mac",
      query: [URLQueryItem(name: "day", value: "2027-01-15")],
      body: nil
    )
    #expect(request.url?.absoluteString == "https://journal.example.dev/api/plan/busy/mac?day=2027-01-15")
    #expect(request.value(forHTTPHeaderField: "CF-Access-Client-Id") == "id.access")
    #expect(request.value(forHTTPHeaderField: "CF-Access-Client-Secret") == "shh")
    #expect(request.value(forHTTPHeaderField: "Content-Type") == nil)
  }
}
