/// A keyboard event seen by the lock's event tap, decoded by the app.
public enum LockKeyEvent: Equatable, Sendable {
  case key(code: Int64)
  case modifiersChanged
  /// An `NX_SYSDEFINED` event: media, volume, brightness and power keys.
  case systemDefined(subtype: Int, data1: Int)
}

/// Decides which keys pass the lock. Only volume and brightness pass:
/// any other key could open an app, and an activated app ends kiosk mode.
public enum LockKeyFilter {
  /// `NX_SUBTYPE_AUX_CONTROL_BUTTONS` in IOKit's `ev_keymap.h`.
  static let auxControlSubtype = 8

  /// `NX_KEYTYPE_*`: sound up/down, brightness up/down, mute, keyboard backlight up/down/toggle.
  static let allowedAuxKeys: Set<Int> = [0, 1, 2, 3, 7, 21, 22, 23]

  /// `kVK_VolumeUp`, `kVK_VolumeDown`, `kVK_Mute`, and the brightness key codes external Apple keyboards send.
  static let allowedKeyCodes: Set<Int64> = [0x48, 0x49, 0x4A, 0x90, 0x91]

  public static func allows(_ event: LockKeyEvent) -> Bool {
    switch event {
    case .key(let code):
      allowedKeyCodes.contains(code)
    case .modifiersChanged:
      false
    case .systemDefined(let subtype, let data1):
      subtype == auxControlSubtype && allowedAuxKeys.contains((data1 & 0xFFFF_0000) >> 16)
    }
  }
}
