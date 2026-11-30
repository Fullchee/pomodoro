import AppKit
import PomodoroCore

/// Session event tap that drops every key the lock filter rejects. Needs Accessibility.
@MainActor
final class KeyTap {
  private var port: CFMachPort?
  private var source: CFRunLoopSource?

  var isEnabled: Bool {
    guard let port else { return false }
    return CGEvent.tapIsEnabled(tap: port)
  }

  /// Returns false when Accessibility is not granted.
  @discardableResult
  func start() -> Bool {
    if port != nil { return isEnabled }
    let systemDefined = CGEventType(rawValue: UInt32(NX_SYSDEFINED))!
    let mask = [CGEventType.keyDown, .keyUp, .flagsChanged, systemDefined]
      .reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
    guard
      let port = unsafe CGEvent.tapCreate(
        tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
        eventsOfInterest: mask, callback: keyTapCallback, userInfo: nil)
    else { return false }
    let source = CFMachPortCreateRunLoopSource(nil, port, 0)
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    CGEvent.tapEnable(tap: port, enable: true)
    self.port = port
    self.source = source
    unsafe KeyTap.active = port
    return true
  }

  func stop() {
    guard let port else { return }
    CGEvent.tapEnable(tap: port, enable: false)
    if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
    CFMachPortInvalidate(port)
    self.port = nil
    source = nil
    unsafe KeyTap.active = nil
  }

  /// The C callback can't capture context; it reads the live port from here to re-enable it.
  nonisolated(unsafe) static var active: CFMachPort?
}

// A C event-tap callback: it must pass events back as Unmanaged and reads the port from a static.
private func keyTapCallback(
  proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
  switch type {
  case .tapDisabledByTimeout, .tapDisabledByUserInput:
    if let port = unsafe KeyTap.active { CGEvent.tapEnable(tap: port, enable: true) }
    return unsafe Unmanaged.passUnretained(event)
  case .keyDown, .keyUp:
    let code = event.getIntegerValueField(.keyboardEventKeycode)
    return LockKeyFilter.allows(.key(code: code)) ? unsafe Unmanaged.passUnretained(event) : nil
  case .flagsChanged:
    return nil
  default:
    guard type.rawValue == UInt32(NX_SYSDEFINED) else { return unsafe Unmanaged.passUnretained(event) }
    guard let ns = NSEvent(cgEvent: event),
      LockKeyFilter.allows(.systemDefined(subtype: Int(ns.subtype.rawValue), data1: ns.data1))
    else { return nil }
    return unsafe Unmanaged.passUnretained(event)
  }
}
