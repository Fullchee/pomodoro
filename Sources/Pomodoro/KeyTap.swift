import AppKit
import PomodoroCore

/// Session event tap that drops every key the lock filter rejects.
///
/// Needs Accessibility.
@MainActor
internal final class KeyTap {
  /// The C callback can't capture context; it reads the live port from here to re-enable it.
  nonisolated(unsafe) internal static var active: CFMachPort?
  /// The lock sets it while it is down; the callback reads it from here for the same reason.
  nonisolated(unsafe) internal static var allowsTyping = false

  private var port: CFMachPort?
  private var source: CFRunLoopSource?

  internal var isEnabled: Bool {
    guard let port else {
      return false
    }
    return CGEvent.tapIsEnabled(tap: port)
  }

  /// Returns false when Accessibility is not granted; `allowsTyping` holds until `stop()`.
  @discardableResult
  internal func start(allowsTyping: Bool) -> Bool {
    unsafe Self.allowsTyping = allowsTyping
    if port != nil {
      return isEnabled
    }
    guard let systemDefined = CGEventType(rawValue: UInt32(NX_SYSDEFINED)) else {
      preconditionFailure("NX_SYSDEFINED is an event type the SDK defines")
    }
    let mask = [CGEventType.keyDown, .keyUp, .flagsChanged, systemDefined]
      .reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
    guard
      let newPort = unsafe CGEvent.tapCreate(
        tap: .cgSessionEventTap,
        place: .headInsertEventTap,
        options: .defaultTap,
        eventsOfInterest: mask,
        callback: keyTapCallback,
        userInfo: nil
      )
    else { return false }
    let newSource = CFMachPortCreateRunLoopSource(nil, newPort, 0)
    CFRunLoopAddSource(CFRunLoopGetMain(), newSource, .commonModes)
    CGEvent.tapEnable(tap: newPort, enable: true)
    port = newPort
    source = newSource
    unsafe Self.active = newPort
    return true
  }

  internal func stop() {
    unsafe Self.allowsTyping = false
    guard let port else {
      return
    }
    CGEvent.tapEnable(tap: port, enable: false)
    if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
    CFMachPortInvalidate(port)
    self.port = nil
    source = nil
    unsafe Self.active = nil
  }

  deinit {
    // stop() removes the tap; the app calls it on unlock.
  }
}

// A C event-tap callback: it must pass events back as Unmanaged and reads the port from a static.
private func keyTapCallback(
  proxy _: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo _: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
  switch type {
  case .tapDisabledByTimeout, .tapDisabledByUserInput:
    if let port = unsafe KeyTap.active { CGEvent.tapEnable(tap: port, enable: true) }
    return unsafe Unmanaged.passUnretained(event)

  case .keyDown, .keyUp:
    let key = LockKeyEvent.key(code: event.getIntegerValueField(.keyboardEventKeycode), modifiers: modifiers(event))
    let allowed = LockKeyFilter.allows(key, allowsTyping: unsafe KeyTap.allowsTyping)
    return allowed ? unsafe Unmanaged.passUnretained(event) : nil

  case .flagsChanged:
    let change = LockKeyEvent.modifiersChanged(modifiers(event))
    let allowed = LockKeyFilter.allows(change, allowsTyping: unsafe KeyTap.allowsTyping)
    return allowed ? unsafe Unmanaged.passUnretained(event) : nil

  default:
    guard type.rawValue == UInt32(NX_SYSDEFINED) else {
      return unsafe Unmanaged.passUnretained(event)
    }
    guard let nsEvent = NSEvent(cgEvent: event),
      LockKeyFilter.allows(.systemDefined(subtype: Int(nsEvent.subtype.rawValue), data1: nsEvent.data1))
    else { return nil }
    return unsafe Unmanaged.passUnretained(event)
  }
}

private func modifiers(_ event: CGEvent) -> KeyModifiers {
  let flags = event.flags
  let pairs: [(CGEventFlags, KeyModifiers)] = [
    (.maskCommand, .command), (.maskControl, .control), (.maskAlternate, .option), (.maskShift, .shift),
    (.maskSecondaryFn, .function),
  ]
  return pairs.reduce(into: KeyModifiers()) { held, pair in
    if flags.contains(pair.0) { held.insert(pair.1) }
  }
}
