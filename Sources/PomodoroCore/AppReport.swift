/// Tampering only the app can see.
public enum AppReport: Codable, Equatable, Sendable {
  case lockEscaped(reason: String)
  case selfTestFailed([String])
}
