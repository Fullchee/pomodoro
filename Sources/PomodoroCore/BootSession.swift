import Foundation

/// Identifies the current boot, so a restart can be told apart from a reboot.
public enum BootSession {
  /// `kern.bootsessionuuid`: changes on every boot.
  public static func current() -> String {
    var size = 0
    // The first call reports the size; the second writes at most that many bytes into the buffer.
    unsafe sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0)
    var buffer = [CChar](repeating: 0, count: size)
    unsafe sysctlbyname("kern.bootsessionuuid", &buffer, &size, nil, 0)
    let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
    guard let uuid = String(bytes: bytes, encoding: .utf8) else {
      preconditionFailure("kern.bootsessionuuid is an ASCII UUID")
    }
    return uuid
  }
}
