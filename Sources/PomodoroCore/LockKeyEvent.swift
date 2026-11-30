/// A keyboard event seen by the lock's event tap, decoded by the app.
public enum LockKeyEvent: Equatable, Sendable {
  case key(code: Int64, modifiers: KeyModifiers = [])
  /// A modifier key went down or up; carries the modifiers held after the change.
  case modifiersChanged(KeyModifiers = [])
  /// An `NX_SYSDEFINED` event: media, volume, brightness and power keys.
  case systemDefined(subtype: Int, data1: Int)
}
