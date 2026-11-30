import Foundation
import Testing

@testable import PomodoroCore

internal let kAlerts = AlertConfig(
  ntfyURL: URL(string: "https://ntfy.sh/secret"),
  healthcheckURL: URL(string: "https://hc-ping.com/uuid")
)

/// A daemon with a password and alert URLs set, and the setup push already delivered.
internal func alerting() async throws -> Harness {
  try await alerting(http: FakeHTTP())
}

internal func alerting(http: FakeHTTP) async throws -> Harness {
  let daemon = try Harness(http: http)
  _ = await daemon.cli(.setPassword(current: nil, new: "holder"))
  #expect(await daemon.cli(.setAlerts(kAlerts, password: "holder")) == .ok)
  await daemon.service.deliver()
  return daemon
}

internal func pushes(_ http: FakeHTTP) -> [String] {
  http.requests.filter { $0.url?.host() == "ntfy.sh" }.compactMap { $0.value(forHTTPHeaderField: "Title") }
}
