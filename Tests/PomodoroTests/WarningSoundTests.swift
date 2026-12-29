import AppKit
import Testing

@testable import Pomodoro

@MainActor
internal struct WarningSoundTests {
  private static func defaults() throws -> UserDefaults {
    let name = "WarningSoundTests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defaults.removePersistentDomain(forName: name)
    return defaults
  }

  private static func toggle(_ sound: WarningSound) {
    let item = sound.menuItem()
    _ = unsafe item.target?.perform(item.action, with: item)
  }

  @Test
  internal func theSoundIsOnAtFirstAndSoftlyFollowsTheAlertVolume() throws {
    let sound = WarningSound(defaults: try Self.defaults())
    var volumes: [Float] = []
    sound.playChime = { volumes.append($0.volume) }
    for alertVolume: Float in [1, 0.5, 0] {
      sound.alertVolume = { alertVolume }
      sound.play()
    }
    #expect(sound.menuItem().state == .on)
    #expect(volumes == [0.25, 0.125, 0])
  }

  @Test
  internal func theMenuTurnsTheSoundOffAndBackOn() throws {
    let sound = WarningSound(defaults: try Self.defaults())
    var plays = 0
    sound.playChime = { _ in plays += 1 }
    Self.toggle(sound)
    sound.play()
    #expect(sound.menuItem().state == .off)
    #expect(plays == 0)
    Self.toggle(sound)
    sound.play()
    #expect(sound.menuItem().state == .on)
    #expect(plays == 1)
  }

  @Test
  internal func theChoiceOutlivesARestart() throws {
    let defaults = try Self.defaults()
    Self.toggle(WarningSound(defaults: defaults))
    #expect(WarningSound(defaults: defaults).menuItem().state == .off)
  }
}
