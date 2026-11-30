public import Foundation

/// Where the daemon sends alerts. Set by the holder with `pomo settings set-alerts`; the ntfy topic is the secret.
public struct AlertConfig: Codable, Equatable, Sendable {
  /// The full topic URL, such as `https://ntfy.sh/<secret topic>`.
  public var ntfyURL: URL?
  /// The healthchecks.io ping URL, such as `https://hc-ping.com/<uuid>`.
  public var healthcheckURL: URL?

  public init(ntfyURL: URL? = nil, healthcheckURL: URL? = nil) {
    self.ntfyURL = ntfyURL
    self.healthcheckURL = healthcheckURL
  }

  /// Alerts carry the secret topic, so only https is accepted.
  public func validate() throws(DaemonError) {
    for url in [ntfyURL, healthcheckURL].compactMap(\.self) where url.scheme != "https" || url.host() == nil {
      throw .invalidAlertURL(url.absoluteString)
    }
  }
}

/// One HTTP call the daemon owes: a push to the holder or a healthchecks ping.
public enum Delivery: Equatable, Sendable {
  case push(title: String, message: String)
  /// `/start` on wake, so healthchecks knows the gap was sleep.
  case pingStart
  case ping

  /// nil when the matching URL isn't set, so there is nothing to send.
  func request(_ config: AlertConfig) -> URLRequest? {
    switch self {
    case .push(let title, let message):
      guard let url = config.ntfyURL else { return nil }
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

public struct HTTPResponse: Equatable, Sendable {
  public var status: Int
  public var body: Data

  public init(status: Int, body: Data = Data()) {
    self.status = status
    self.body = body
  }

  public var succeeded: Bool { (200..<300).contains(status) }
}

/// Sends a request and returns the HTTP status and body. A fake in tests.
public protocol HTTPClient: Sendable {
  func send(_ request: URLRequest) async throws -> HTTPResponse
}

public struct URLSessionHTTPClient: HTTPClient {
  public init() {}

  public func send(_ request: URLRequest) async throws -> HTTPResponse {
    var request = request
    request.timeoutInterval = 15
    let (body, response) = try await URLSession.shared.data(for: request)
    return HTTPResponse(status: (response as? HTTPURLResponse)?.statusCode ?? 0, body: body)
  }
}
