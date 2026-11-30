import CoreAudio
import CoreGraphics
import CoreMediaIO
import Foundation

/// Reads `Activity` from the running Mac.
///
/// Only reads device state; never opens the mic or camera.
/// Every `unsafe` below is a CoreAudio or CoreMediaIO property read into a buffer sized by the size it reports.
public enum SystemActivity {
  /// CoreAudio refused to report a property, so the list it holds is unknown rather than empty.
  internal struct PropertyUnreadable: Error {}

  /// Reads idle time and the call reading now.
  public static func read() -> Activity {
    Activity(idleSeconds: idleSeconds(), call: callReading())
  }

  /// `kCGAnyInputEventType` (~0) covers keyboard, mouse and tablet input.
  ///
  /// Needs no permission.
  internal static func idleSeconds() -> Int {
    guard let anyInput = CGEventType(rawValue: ~0) else {
      preconditionFailure("CGEventType accepts any raw value, including kCGAnyInputEventType")
    }
    return Int(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput))
  }

  internal static func callReading() -> CallReading {
    CallReading(micInUse: micInUse(), cameraInUse: cameraInUse(), micApps: try? micApps())
  }

  // MARK: CoreAudio

  private static func address(
    _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope
  ) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
  }

  private static func objects(
    _ selector: AudioObjectPropertySelector, of object: AudioObjectID = AudioObjectID(kAudioObjectSystemObject)
  ) throws(PropertyUnreadable) -> [AudioObjectID] {
    var property = address(selector, scope: kAudioObjectPropertyScopeGlobal)
    var size: UInt32 = 0
    guard unsafe AudioObjectGetPropertyDataSize(object, &property, 0, nil, &size) == noErr else {
      throw PropertyUnreadable()
    }
    var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    guard unsafe AudioObjectGetPropertyData(object, &property, 0, nil, &size, &ids) == noErr else {
      throw PropertyUnreadable()
    }
    return ids
  }

  private static func uint32(_ selector: AudioObjectPropertySelector, of object: AudioObjectID) -> UInt32? {
    var property = address(selector, scope: kAudioObjectPropertyScopeGlobal)
    var value: UInt32 = 0
    var size = UInt32(MemoryLayout<UInt32>.size)
    guard unsafe AudioObjectGetPropertyData(object, &property, 0, nil, &size, &value) == noErr else {
      return nil
    }
    return value
  }

  private static func hasInput(_ device: AudioObjectID) -> Bool {
    var property = address(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeInput)
    var size: UInt32 = 0
    return unsafe AudioObjectGetPropertyDataSize(device, &property, 0, nil, &size) == noErr && size > 0
  }

  internal static func micInUse() -> Bool {
    ((try? objects(kAudioHardwarePropertyDevices)) ?? []).contains { device in
      hasInput(device) && uint32(kAudioDevicePropertyDeviceIsRunningSomewhere, of: device) == 1
    }
  }

  /// Bundle IDs of processes recording input, or `pid N` for a process without one.
  internal static func micApps() throws(PropertyUnreadable) -> [String] {
    let processes = try objects(kAudioHardwarePropertyProcessObjectList)
    return processes.filter { uint32(kAudioProcessPropertyIsRunningInput, of: $0) == 1 }.map(processName)
  }

  private static func processName(_ process: AudioObjectID) -> String {
    var property = address(kAudioProcessPropertyBundleID, scope: kAudioObjectPropertyScopeGlobal)
    var name: Unmanaged<CFString>?
    var size = UInt32(unsafe MemoryLayout<Unmanaged<CFString>?>.size)
    let status = unsafe AudioObjectGetPropertyData(process, &property, 0, nil, &size, &name)
    if status == noErr, let bundleID = unsafe name?.takeRetainedValue() as String?, !bundleID.isEmpty {
      return bundleID
    }
    return "pid \(uint32(kAudioProcessPropertyPID, of: process).map { Int32(bitPattern: $0) } ?? -1)"
  }

  // MARK: CoreMediaIO

  internal static func cameraInUse() -> Bool {
    var devices = CMIOObjectPropertyAddress(
      mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
      mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
      mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
    )
    let system = CMIOObjectID(kCMIOObjectSystemObject)
    var size: UInt32 = 0
    guard unsafe CMIOObjectGetPropertyDataSize(system, &devices, 0, nil, &size) == noErr else {
      return false
    }
    var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
    var used: UInt32 = 0
    guard unsafe CMIOObjectGetPropertyData(system, &devices, 0, nil, size, &used, &ids) == noErr else {
      return false
    }
    return ids.contains { camera in
      var running = CMIOObjectPropertyAddress(
        mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
        mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard),
        mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard)
      )
      var value: UInt32 = 0
      var read: UInt32 = 0
      let valueSize = UInt32(MemoryLayout<UInt32>.size)
      return unsafe CMIOObjectGetPropertyData(camera, &running, 0, nil, valueSize, &read, &value) == noErr
        && value != 0
    }
  }
}
