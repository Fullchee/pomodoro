import PomodoroCore
import Testing

private let kAuxControlSubtype = 8

private let kKeyTypeShift = 16

private let kKeyStateShift = 8

private let kKeyDownState = 0xA

private let kKeyUpState = 0xB

/// Builds `data1` for an aux control button event: key type in the high 16 bits, key state below.
private func aux(_ keyType: Int, keyDown: Bool = true) -> LockKeyEvent {
  .systemDefined(
    subtype: kAuxControlSubtype,
    data1: (keyType << kKeyTypeShift) | ((keyDown ? kKeyDownState : kKeyUpState) << kKeyStateShift)
  )
}

internal struct LockKeyFilterTests {
  @Test(arguments: [0, 1, 2, 3, 7, 21, 22, 23])
  internal func volumeAndBrightnessKeysPass(keyType: Int) {
    #expect(LockKeyFilter.allows(aux(keyType)))
  }

  @Test
  internal func keyUpOfAnAllowedKeyPasses() {
    #expect(LockKeyFilter.allows(aux(0, keyDown: false)))
  }

  @Test(arguments: [16, 17, 18, 19, 20, 14, 6])
  internal func mediaEjectAndPowerKeysAreDropped(keyType: Int) {
    #expect(!LockKeyFilter.allows(aux(keyType)))
  }

  @Test
  internal func otherSystemDefinedSubtypesAreDropped() {
    #expect(!LockKeyFilter.allows(.systemDefined(subtype: 1, data1: 0)))
  }

  @Test(arguments: [Int64(0x48), 0x49, 0x4A, 0x90, 0x91])
  internal func volumeAndBrightnessKeyCodesPass(code: Int64) {
    #expect(LockKeyFilter.allows(.key(code: code, modifiers: [])))
  }

  @Test(arguments: [Int64(0x30), 0x0C, 0x35, 0x31, 0x00])
  internal func shortcutKeysAreDropped(code: Int64) {
    #expect(!LockKeyFilter.allows(.key(code: code, modifiers: [])))
  }

  @Test
  internal func modifierChangesAreDropped() {
    #expect(!LockKeyFilter.allows(.modifiersChanged([])))
  }
}
