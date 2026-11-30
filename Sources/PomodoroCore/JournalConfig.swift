public import Foundation

/// Where the daemon syncs: the Journal Worker and the Macs' Access service token.
///
/// Kept in the root-owned config.
public struct JournalConfig: Codable, Equatable, Sendable {
  /// The device name used when none is given.
  public static let defaultDevice = "mac"
  /// The longest device name allowed.
  public static let maxDeviceLength = 40

  /// The Journal Worker's base URL.
  public var baseURL: URL
  /// Names this Mac in the Journal, such as `mac` or `work-mac`.
  public var device: String
  /// `CF-Access-Client-Id` of the Access service token.
  public var clientID: String
  /// `CF-Access-Client-Secret` of the Access service token.
  public var clientSecret: String

  /// Creates a config from the Worker URL, device name and service token.
  public init(baseURL: URL, device: String, clientID: String, clientSecret: String) {
    self.baseURL = baseURL
    self.device = device
    self.clientID = clientID
    self.clientSecret = clientSecret
  }

  internal static func isDeviceName(_ name: String) -> Bool {
    let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-")
    guard let first = name.first, first != "-", name.count <= maxDeviceLength else {
      return false
    }
    return name.allSatisfy(allowed.contains)
  }

  /// The token is a secret, so only https is accepted.
  ///
  /// The device name matches the Worker's `DEVICE_NAME`.
  public func validate() throws(DaemonError) {
    guard baseURL.scheme == "https", baseURL.host() != nil else {
      throw .invalidJournal("The Journal URL must be https: \(baseURL.absoluteString)")
    }
    guard Self.isDeviceName(device) else {
      throw .invalidJournal(
        "The device name must be 1-40 lowercase letters, digits or dashes, starting with a letter or digit."
      )
    }
    guard !clientID.isEmpty, !clientSecret.isEmpty else {
      throw .invalidJournal("The Access service token needs both the client id and the secret.")
    }
  }

  internal func request(_ method: String, _ path: String, query: [URLQueryItem], body: Data?) -> URLRequest {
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
