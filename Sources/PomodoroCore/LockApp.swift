public import Foundation
import Synchronization

/// Only the installed lock app may attach.
///
/// Its binary is root-owned, so another process can't pose as it
/// to keep the daemon from noticing that the real app is gone.
public enum LockApp {
  /// Where the installed lock app's binary lives.
  public static let executablePath = "/Applications/Pomodoro.app/Contents/MacOS/Pomodoro"

  /// `PROC_PIDPATHINFO_MAXSIZE` is 4 path lengths; the C macro doesn't import into Swift.
  private static let pidPathMaxSizeInPaths = 4

  /// The executable behind a process id, or nil when the process is gone.
  public static func executable(of pid: pid_t) -> String? {
    var buffer = [CChar](repeating: 0, count: pidPathMaxSizeInPaths * Int(MAXPATHLEN))
    // proc_pidpath writes at most buffer.count bytes into the buffer it is given.
    guard unsafe proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else {
      return nil
    }
    return String(bytes: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, encoding: .utf8)
  }

  /// Whether a process runs the installed lock app's binary.
  public static func isInstalledApp(_ pid: pid_t) -> Bool {
    executable(of: pid) == executablePath
  }
}
