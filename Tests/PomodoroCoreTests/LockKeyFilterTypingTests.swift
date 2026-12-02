import PomodoroCore
import Testing

internal struct LockKeyFilterTypingTests {
  @Test(arguments: [Int64(0x00), 0x0C, 0x31, 0x24, 0x33, 0x30, 0x4C])
  internal func typingKeysPassWhileTheIntentionFieldShows(code: Int64) {
    #expect(LockKeyFilter.allows(.key(code: code, modifiers: []), allowsTyping: true))
    #expect(LockKeyFilter.allows(.key(code: code, modifiers: .shift), allowsTyping: true))
  }

  @Test(arguments: [KeyModifiers.command, .control, .option, .function, [.command, .shift]])
  internal func shortcutsStayDroppedWhileTyping(modifiers: KeyModifiers) {
    #expect(!LockKeyFilter.allows(.key(code: 0x31, modifiers: modifiers), allowsTyping: true))
  }

  @Test(arguments: [Int64(0x35), 0x7A, 0x60])
  internal func escapeAndFunctionKeysStayDroppedWhileTyping(code: Int64) {
    #expect(!LockKeyFilter.allows(.key(code: code, modifiers: []), allowsTyping: true))
  }

  @Test(arguments: [Int64(0x7B), 0x7C, 0x7D, 0x7E, 0x75])
  internal func arrowsPassWithTheFnFlagMacOSAdds(code: Int64) {
    #expect(LockKeyFilter.allows(.key(code: code, modifiers: .function), allowsTyping: true))
    #expect(!LockKeyFilter.allows(.key(code: code, modifiers: .command), allowsTyping: true))
  }

  @Test
  internal func onlyShiftChangesPassWhileTyping() {
    #expect(LockKeyFilter.allows(.modifiersChanged(.shift), allowsTyping: true))
    #expect(LockKeyFilter.allows(.modifiersChanged([]), allowsTyping: true))
    #expect(!LockKeyFilter.allows(.modifiersChanged(.function), allowsTyping: true))
    #expect(!LockKeyFilter.allows(.modifiersChanged(.command), allowsTyping: true))
  }

  @Test(arguments: [Int64(0x33), 0x75, 0x7B, 0x7C])
  internal func optionPassesWithDeleteAndArrowsForWordEdits(code: Int64) {
    #expect(LockKeyFilter.allows(.key(code: code, modifiers: .option), allowsTyping: true))
    #expect(LockKeyFilter.allows(.key(code: code, modifiers: [.option, .shift]), allowsTyping: true))
    #expect(!LockKeyFilter.allows(.key(code: code, modifiers: .option), allowsTyping: false))
  }

  @Test(arguments: [Int64(0x31), 0x00, 0x24])
  internal func optionStaysDroppedWithSpaceAndLetters(code: Int64) {
    #expect(!LockKeyFilter.allows(.key(code: code, modifiers: .option), allowsTyping: true))
  }
}
