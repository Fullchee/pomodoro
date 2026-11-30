/// What the mic and camera are doing. The app reads it in the login session; the daemon decides if it's a call.
public struct CallReading: Codable, Equatable, Sendable {
  /// Dictation apps open the mic without a call. Bundle IDs as CoreAudio's process objects report them.
  public static let dictationApps: Set<String> = [
    "com.electron.wispr-flow",
    "com.apple.SpeechRecognitionCore.speechrecognitiond",
    "com.apple.assistantd",
    "com.apple.corespeechd",
    "com.kitlangton.Hex",
  ]

  public static let none = CallReading(micInUse: false, cameraInUse: false, micApps: [])

  /// `kAudioDevicePropertyDeviceIsRunningSomewhere` on any input device.
  public var micInUse: Bool
  /// `kCMIODevicePropertyDeviceIsRunningSomewhere` on any camera.
  public var cameraInUse: Bool
  /// Apps recording from the mic, from CoreAudio process objects. nil when that list can't be read.
  public var micApps: [String]?

  public init(micInUse: Bool, cameraInUse: Bool, micApps: [String]?) {
    self.micInUse = micInUse
    self.cameraInUse = cameraInUse
    self.micApps = micApps
  }

  /// A device that also plays audio reports "running" for music, so with a process list only recording apps count.
  public var isCall: Bool {
    if cameraInUse { return true }
    guard micInUse else { return false }
    guard let micApps else { return true }
    return micApps.contains { !Self.dictationApps.contains($0) }
  }
}

/// The app's report with each poll: input idle time and the call reading.
public struct Activity: Codable, Equatable, Sendable {
  /// Input in the last minute makes the user active, which allows auto-start.
  public static let activeSeconds = 60

  /// Seconds since the last keyboard, mouse or trackpad input.
  public var idleSeconds: Int
  public var call: CallReading

  public init(idleSeconds: Int, call: CallReading) {
    self.idleSeconds = idleSeconds
    self.call = call
  }

  public var isActive: Bool { idleSeconds < Self.activeSeconds }
}
