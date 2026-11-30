public import Foundation

/// Where the daemon sends alerts.
///
/// Set by the holder with `pomo settings set-alerts`; the ntfy topic is the secret.
public struct AlertConfig: Codable, Equatable, Sendable {
  /// The full topic URL, such as `https://ntfy.sh/<secret topic>`.
  public var ntfyURL: URL?
  /// The healthchecks.io ping URL, such as `https://hc-ping.com/<uuid>`.
  public var healthcheckURL: URL?

  /// Creates an alert config with optional ntfy and healthchecks URLs.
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
