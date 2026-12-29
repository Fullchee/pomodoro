import AppKit

/// The soft chime at the urgent warning, and the menu item that turns it off.
@MainActor
internal final class WarningSound: NSObject {
  private static let mutedKey = "warningSoundMuted"
  /// At most a quarter of the Mac's own volume, so the chime can't startle.
  private static let loudest: Float = 0.25
  private static let fullAlertVolume: Float = 100

  private let defaults: UserDefaults
  private let chime = NSSound(named: "Purr")

  /// Plays the chime; tests replace it to stay silent.
  internal var playChime: (NSSound) -> Void = { $0.play() }

  /// The Mac's alert volume, from 0 to 1; tests replace it to stay independent of the Mac.
  internal var alertVolume: @MainActor () -> Float = WarningSound.systemAlertVolume

  private var isMuted: Bool {
    get { defaults.bool(forKey: Self.mutedKey) }
    set { defaults.set(newValue, forKey: Self.mutedKey) }
  }

  /// `defaults` remembers whether the sound is off.
  internal init(defaults: UserDefaults) {
    self.defaults = defaults
    super.init()
  }

  /// Only AppleScript exposes the alert volume; it has no value on a Mac without a sound output.
  private static func systemAlertVolume() -> Float {
    let script = NSAppleScript(source: "alert volume of (get volume settings)")
    guard let percent = unsafe script?.executeAndReturnError(nil).int32Value else {
      return 0
    }
    return Float(percent) / fullAlertVolume
  }

  /// Plays the chime as loud as the Mac's alert volume allows, unless the sound is off.
  internal func play() {
    guard !isMuted, let chime else {
      return
    }
    chime.volume = Self.loudest * alertVolume()
    playChime(chime)
  }

  /// Checked while the sound is on.
  internal func menuItem() -> NSMenuItem {
    let item = NSMenuItem(title: "Play warning sound", action: #selector(toggle), keyEquivalent: "")
    item.target = self
    item.state = isMuted ? .off : .on
    return item
  }

  @objc
  private func toggle() {
    isMuted.toggle()
  }

  deinit {
    // Lives as long as the app; nothing to release.
  }
}
