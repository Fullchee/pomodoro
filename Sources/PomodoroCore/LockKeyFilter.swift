/// Decides which keys pass the lock.
///
/// Volume and brightness always pass. While the lock asks for an intention, plain typing keys pass too, with Shift at
/// most: any shortcut could open an app, and an activated app ends kiosk mode. Option also passes with Delete and the
/// editing keys, for word moves and deletes; launchers bind Option to Space and letters, not to these keys.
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

  /// Forward Delete and the arrows, which macOS sends with fn.
  private enum EditingKey: Int64, CaseIterable {
    case downArrow = 0x7D
    case forwardDelete = 0x75
    case leftArrow = 0x7B
    case rightArrow = 0x7C
    case upArrow = 0x7E
  }

  /// `NX_SUBTYPE_AUX_CONTROL_BUTTONS` in IOKit's `ev_keymap.h`.
  internal static let auxControlSubtype = 8

  internal static let allowedAuxKeys = Set(AuxKey.allCases.map(\.rawValue))

  internal static let allowedKeyCodes = Set(KeyCode.allCases.map(\.rawValue))

  /// `kVK_Delete`: codes from `kVK_ANSI_A` up to it are letters, digits, punctuation, Return, Tab, Space and Delete.
  private static let lastTypingKeyCode: Int64 = 0x33
  private static let deleteKeyCode = lastTypingKeyCode
  /// `kVK_ANSI_KeypadEnter`.
  private static let keypadEnterKeyCode: Int64 = 0x4C

  /// Escape and the function keys stay out.
  private static let typingKeyCodes = Set(0...lastTypingKeyCode).union([keypadEnterKeyCode])
  private static let editingKeyCodes = Set(EditingKey.allCases.map(\.rawValue))

  /// A system-defined event carries its aux key in the high 16 bits of `data1`.
  private static let auxKeyMask = 0xFFFF_0000
  private static let auxKeyShift = 16

  /// Whether a key event may pass the lock; `allowsTyping` is true while the intention field is shown.
  public static func allows(_ event: LockKeyEvent, allowsTyping: Bool = false) -> Bool {
    switch event {
    case .key(let code, let modifiers):
      allowedKeyCodes.contains(code) || (allowsTyping && isTypingKey(code: code, modifiers: modifiers))

    case .modifiersChanged(let modifiers):
      allowsTyping && KeyModifiers.shift.isSuperset(of: modifiers)

    case .systemDefined(let subtype, let data1):
      subtype == auxControlSubtype && allowedAuxKeys.contains((data1 & auxKeyMask) >> auxKeyShift)
    }
  }

  private static func isTypingKey(code: Int64, modifiers: KeyModifiers) -> Bool {
    if code == deleteKeyCode {
      return KeyModifiers([.shift, .option]).isSuperset(of: modifiers)
    }
    if typingKeyCodes.contains(code) {
      return KeyModifiers.shift.isSuperset(of: modifiers)
    }
    return editingKeyCodes.contains(code) && KeyModifiers([.shift, .option, .function]).isSuperset(of: modifiers)
  }
}
