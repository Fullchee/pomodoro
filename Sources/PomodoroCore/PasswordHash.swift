import CommonCrypto
public import Foundation
import Security

/// A salted PBKDF2-SHA256 hash of the settings password.
///
/// The daemon stores it in its root-owned config,
/// not the Keychain, so my login can't read or replace it.
public struct PasswordHash: Codable, Equatable, Sendable {
  /// OWASP's 2023 figure for PBKDF2-SHA256; it also slows guessing over XPC.
  public static let defaultIterations = 600_000
  /// Salts are 16 random bytes.
  private static let saltLength = 16

  /// The random salt.
  public var salt: Data
  /// The PBKDF2 iteration count.
  public var iterations: Int
  /// The derived hash.
  public var hash: Data

  /// Hashes a password with the given salt and iteration count.
  public init(password: String, iterations: Int = defaultIterations, salt: Data = Self.randomSalt()) {
    self.salt = salt
    self.iterations = iterations
    hash = Self.derive(password, salt: salt, iterations: iterations)
  }

  /// Returns 16 random bytes for a new salt.
  public static func randomSalt() -> Data {
    var bytes = [UInt8](repeating: 0, count: saltLength)
    // SecRandomCopyBytes writes exactly bytes.count bytes into the array.
    precondition(unsafe SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess)
    return Data(bytes)
  }

  private static func derive(_ password: String, salt: Data, iterations: Int) -> Data {
    let secret = Array(password.utf8)
    var output = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
    // CommonCrypto reads salt.count bytes from the salt and writes output.count bytes to the output.
    let status = unsafe salt.withUnsafeBytes { saltBytes in
      unsafe CCKeyDerivationPBKDF(
        CCPBKDFAlgorithm(kCCPBKDF2),
        password,
        secret.count,
        saltBytes.bindMemory(to: UInt8.self).baseAddress,
        salt.count,
        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
        UInt32(iterations),
        &output,
        output.count
      )
    }
    precondition(status == kCCSuccess)
    return Data(output)
  }

  /// Whether a password hashes to the stored hash.
  public func matches(_ password: String) -> Bool {
    let candidate = Self.derive(password, salt: salt, iterations: iterations)
    // Constant time, so response timing leaks nothing about the hash.
    return candidate.count == hash.count && zip(candidate, hash).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
  }
}
