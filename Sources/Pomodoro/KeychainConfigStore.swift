import Foundation
import Security

/// Keeps a task source's config in one login Keychain item.
internal struct KeychainConfigStore: TaskSourceConfigStore {
  internal enum KeychainError: Error, CustomStringConvertible {
    case status(OSStatus)

    internal var description: String {
      switch self {
      case .status(let status):
        "Keychain error \(status): \(SecCopyErrorMessageString(status, nil) as String? ?? "unknown")"
      }
    }
  }

  /// Names the Keychain item that holds the config.
  internal let service: String

  private var query: [CFString: Any] {
    [kSecClass: kSecClassGenericPassword, kSecAttrService: service]
  }

  internal func load() -> Data? {
    var item = query
    item[kSecReturnData] = true
    var result: CFTypeRef?
    // The Keychain writes the item's data into `result`, which this function owns for the call.
    let status = unsafe SecItemCopyMatching(item as CFDictionary, &result)
    return status == errSecSuccess ? result as? Data : nil
  }

  internal func save(_ config: Data?) throws {
    SecItemDelete(query as CFDictionary)
    guard let config else {
      return
    }
    var item = query
    item[kSecValueData] = config
    let status = SecItemAdd(item as CFDictionary, nil)
    guard status == errSecSuccess else {
      throw KeychainError.status(status)
    }
  }
}
