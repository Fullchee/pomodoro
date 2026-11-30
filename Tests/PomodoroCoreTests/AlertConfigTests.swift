import Foundation
import Testing

@testable import PomodoroCore

@Suite
internal struct AlertConfigTests {
  @Test
  internal func httpsOnly() throws {
    try AlertConfig().validate()
    try AlertConfig(
      ntfyURL: URL(string: "https://ntfy.sh/secret"), healthcheckURL: URL(string: "https://hc-ping.com/u")
    )
    .validate()
    #expect(throws: DaemonError.invalidAlertURL("http://ntfy.sh/secret")) {
      try AlertConfig(ntfyURL: URL(string: "http://ntfy.sh/secret")).validate()
    }
    #expect(throws: DaemonError.invalidAlertURL("https:secret")) {
      try AlertConfig(healthcheckURL: URL(string: "https:secret")).validate()
    }
  }

  @Test
  internal func pushIsAPostToTheTopic() throws {
    let config = AlertConfig(ntfyURL: URL(string: "https://ntfy.sh/secret"))
    let request = try #require(Delivery.push(title: "T", message: "M").request(config))
    #expect(request.httpMethod == "POST")
    #expect(request.url?.absoluteString == "https://ntfy.sh/secret")
    #expect(request.value(forHTTPHeaderField: "Title") == "T")
    #expect(request.value(forHTTPHeaderField: "Priority") == "high")
    #expect(request.httpBody == Data("M".utf8))
  }

  @Test
  internal func pingsHitTheCheck() {
    let config = AlertConfig(healthcheckURL: URL(string: "https://hc-ping.com/uuid"))
    #expect(Delivery.ping.request(config)?.url?.absoluteString == "https://hc-ping.com/uuid")
    #expect(Delivery.pingStart.request(config)?.url?.absoluteString == "https://hc-ping.com/uuid/start")
  }

  @Test
  internal func nothingToSendWithoutURLs() {
    for delivery in [Delivery.push(title: "T", message: "M"), .ping, .pingStart] {
      #expect(delivery.request(AlertConfig()) == nil)
    }
  }
}
