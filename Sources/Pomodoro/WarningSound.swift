import AppKit

/// The soft chime at the urgent warning, and the menu item that turns it off.
@MainActor
internal final class WarningSound: NSObject {
  private static let mutedKey = "warningSoundMuted"
  /// A quarter of the Mac's own volume, so the chime can't startle.
  private static let volume: Float = 0.25

  private let defaults: UserDefaults
  private let chime = NSSound(named: "Purr")

  /// Plays the chime; tests replace it to stay silent.
  internal var playChime: (NSSound) -> Void = { $0.play() }

  private var isMuted: Bool {
    get { defaults.bool(forKey: Self.mutedKey) }
    set { defaults.set(newValue, forKey: Self.mutedKey) }
  }

  /// `defaults` remembers whether the sound is off.
  internal init(defaults: UserDefaults) {
    self.defaults = defaults
    super.init()
    chime?.volume = Self.volume
  }

  /// Plays the chime, unless the sound is off.
  internal func play() {
    guard !isMuted, let chime else {
      return
    }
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
