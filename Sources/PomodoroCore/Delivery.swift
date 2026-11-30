import Foundation

/// One HTTP call the daemon owes: a push to the holder or a healthchecks ping.
public enum Delivery: Equatable, Sendable {
  case ping
  /// `/start` on wake, so healthchecks knows the gap was sleep.
  case pingStart
  case push(title: String, message: String)

  /// nil when the matching URL isn't set, so there is nothing to send.
  internal func request(_ config: AlertConfig) -> URLRequest? {
    switch self {
    case .push(let title, let message):
      guard let url = config.ntfyURL else {
        return nil
      }
      var request = URLRequest(url: url)
      request.httpMethod = "POST"
      request.httpBody = Data(message.utf8)
      request.setValue(title, forHTTPHeaderField: "Title")
      request.setValue("high", forHTTPHeaderField: "Priority")
      request.setValue("warning", forHTTPHeaderField: "Tags")
      return request

    case .pingStart:
      return config.healthcheckURL.map { URLRequest(url: $0.appending(path: "start")) }

    case .ping:
      return config.healthcheckURL.map { URLRequest(url: $0) }
    }
  }
}
