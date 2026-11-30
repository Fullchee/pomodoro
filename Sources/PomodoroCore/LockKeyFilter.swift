/// Decides which keys pass the lock.
///
/// Only volume and brightness pass:
/// any other key could open an app, and an activated app ends kiosk mode.
public enum LockKeyFilter {
  /// `NX_KEYTYPE_*` in IOKit's `ev_keymap.h`: sound, brightness, mute and keyboard backlight.
  private enum AuxKey: Int, CaseIterable {
    case brightnessDown = 3
    case brightnessUp = 2
    case illuminationDown = 22
    case illuminationToggle = 23
    case illuminationUp = 21
    case mute = 7
    case soundDown = 1
    case soundUp = 0
  }

  /// `kVK_VolumeUp`, `kVK_VolumeDown`, `kVK_Mute`, and the brightness key codes external Apple keyboards send.
  private enum KeyCode: Int64, CaseIterable {
    case brightnessDown = 0x91
    case brightnessUp = 0x90
    case mute = 0x4A
    case volumeDown = 0x49
    case volumeUp = 0x48
  }

  /// `NX_SUBTYPE_AUX_CONTROL_BUTTONS` in IOKit's `ev_keymap.h`.
  internal static let auxControlSubtype = 8

  internal static let allowedAuxKeys = Set(AuxKey.allCases.map(\.rawValue))

  internal static let allowedKeyCodes = Set(KeyCode.allCases.map(\.rawValue))

  /// A system-defined event carries its aux key in the high 16 bits of `data1`.
  private static let auxKeyMask = 0xFFFF_0000
  private static let auxKeyShift = 16

  /// Whether a key event may pass the lock.
  public static func allows(_ event: LockKeyEvent) -> Bool {
    switch event {
    case .key(let code):
      allowedKeyCodes.contains(code)

    case .modifiersChanged:
      false

    case .systemDefined(let subtype, let data1):
      subtype == auxControlSubtype && allowedAuxKeys.contains((data1 & auxKeyMask) >> auxKeyShift)
    }
  }
}
