import PomodoroCore
import Testing

/// Builds `data1` for an aux control button event: key type in the high 16 bits, key state below.
private func aux(_ keyType: Int, keyDown: Bool = true) -> LockKeyEvent {
  .systemDefined(subtype: 8, data1: (keyType << 16) | ((keyDown ? 0xA : 0xB) << 8))
}

struct LockKeyFilterTests {
  @Test(arguments: [0, 1, 2, 3, 7, 21, 22, 23])
  func volumeAndBrightnessKeysPass(keyType: Int) {
    #expect(LockKeyFilter.allows(aux(keyType)))
  }

  @Test func keyUpOfAnAllowedKeyPasses() {
    #expect(LockKeyFilter.allows(aux(0, keyDown: false)))
  }

  @Test(arguments: [16, 17, 18, 19, 20, 14, 6])
  func mediaEjectAndPowerKeysAreDropped(keyType: Int) {
    #expect(!LockKeyFilter.allows(aux(keyType)))
  }

  @Test func otherSystemDefinedSubtypesAreDropped() {
    #expect(!LockKeyFilter.allows(.systemDefined(subtype: 1, data1: 0)))
  }

  @Test(arguments: [Int64(0x48), 0x49, 0x4A, 0x90, 0x91])
  func volumeAndBrightnessKeyCodesPass(code: Int64) {
    #expect(LockKeyFilter.allows(.key(code: code)))
  }

  @Test(arguments: [Int64(0x30), 0x0C, 0x35, 0x31, 0x00])
  func shortcutKeysAreDropped(code: Int64) {
    #expect(!LockKeyFilter.allows(.key(code: code)))
  }

  @Test func modifierChangesAreDropped() {
    #expect(!LockKeyFilter.allows(.modifiersChanged))
  }
}
