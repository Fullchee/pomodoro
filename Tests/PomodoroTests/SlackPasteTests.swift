import AppKit
import Testing

@testable import Pomodoro

@MainActor
@Suite
internal struct SlackPasteTests {
  private static let header = "<meta charset=\"utf-8\">"

  private static func note(_ parts: [(String, NSFont)]) -> NSAttributedString {
    let note = NSMutableAttributedString()
    for (text, font) in parts {
      note.append(NSAttributedString(string: text, attributes: [.font: font]))
    }
    return note
  }

  @Test
  internal func nestsBulletListsByLevel() {
    let plain = NSFont.systemFont(ofSize: 16)
    let note = Self.note([("Yesterday\n• fix\n\t• test\n• ship\nBlockers", plain)])
    let list = "<ul><li>fix<ul><li>test</li></ul></li><li>ship</li></ul>"
    #expect(SlackPaste.html(note) == Self.header + "<div>Yesterday</div>" + list + "<div>Blockers</div>")
  }

  @Test
  internal func keepsBoldAndItalicRunsAndEscapesMarkup() {
    let plain = NSFont.systemFont(ofSize: 16)
    let bold = NSFont.boldSystemFont(ofSize: 16)
    let italic = NSFontManager.shared.convert(plain, toHaveTrait: .italicFontMask)
    let note = Self.note([("• ", plain), ("PR", bold), (" for <a> & ", plain), ("b", italic)])
    #expect(SlackPaste.html(note) == Self.header + "<ul><li><b>PR</b> for &lt;a&gt; &amp; <i>b</i></li></ul>")
  }

  @Test
  internal func keepsBlankLinesBetweenParagraphs() {
    let note = Self.note([("a\n\nb", .systemFont(ofSize: 16))])
    #expect(SlackPaste.html(note) == Self.header + "<div>a</div><div><br></div><div>b</div>")
  }
}
