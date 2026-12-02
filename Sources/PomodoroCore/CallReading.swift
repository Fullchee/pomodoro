/// What the mic and camera are doing.
///
/// The app reads it in the login session; the daemon decides if it's a call.
public struct CallReading: Codable, Equatable, Sendable {
  /// Dictation apps open the mic without a call.
  ///
  /// Bundle IDs as CoreAudio's process objects report them.
  public static let dictationApps: Set<String> = [
    "com.electron.wispr-flow",
    "com.apple.SpeechRecognitionCore.speechrecognitiond",
    "com.apple.assistantd",
    "com.apple.corespeechd",
    "com.kitlangton.Hex",
  ]

  /// A reading with the mic and camera both off.
  public static let noCall = Self(micInUse: false, cameraInUse: false, micApps: [])

  /// `kAudioDevicePropertyDeviceIsRunningSomewhere` on any input device.
  public var micInUse: Bool
  /// `kCMIODevicePropertyDeviceIsRunningSomewhere` on any camera.
  public var cameraInUse: Bool
  /// Apps recording from the mic, from CoreAudio process objects. nil when that list can't be read.
  ///
  /// Optional on purpose: nil (unreadable, counts as a call) differs from [] (nobody recording).
  public var micApps: [String]?  // swiftlint:disable:this discouraged_optional_collection

  /// The recording apps for a log line: "none" for an empty list, "unknown" when it can't be read.
  public var micAppsText: String {
    micApps.map { $0.isEmpty ? "none" : $0.joined(separator: ", ") } ?? "unknown"
  }

  /// A device that also plays audio reports "running" for music, so with a process list only recording apps count.
  public var isCall: Bool {
    if cameraInUse {
      return true
    }
    guard micInUse else {
      return false
    }
    guard let micApps else {
      return true
    }
    return micApps.contains { !Self.dictationApps.contains($0) }
  }

  /// Creates a reading from the mic, camera and recording apps.
  public init(
    micInUse: Bool,
    cameraInUse: Bool,
    micApps: [String]?  // swiftlint:disable:this discouraged_optional_collection
  ) {
    self.micInUse = micInUse
    self.cameraInUse = cameraInUse
    self.micApps = micApps
  }
}
