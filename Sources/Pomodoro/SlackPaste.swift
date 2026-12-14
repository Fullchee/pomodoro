import AppKit
import PomodoroCore

/// Turns the stand-up note into HTML, which Slack's message box pastes with its bold, italics and bullet lists.
@MainActor
internal enum SlackPaste {
  /// Puts the note on the clipboard as HTML, with the plain text for apps that take no HTML.
  internal static func copy(_ note: NSAttributedString) {
    let board = NSPasteboard.general
    board.clearContents()
    board.setString(html(note), forType: .html)
    board.setString(note.string, forType: .string)
  }

  internal static func html(_ note: NSAttributedString) -> String {
    var html = "<meta charset=\"utf-8\">"
    var openLists = 0
    var location = 0
    for stored in note.string.components(separatedBy: "\n") {
      let line = StandupLine(stored)
      let length = stored.utf16.count
      let prefixLength = length - line.text.utf16.count
      let textRange = NSRange(location: location + prefixLength, length: length - prefixLength)
      let text = inline(note.attributedSubstring(from: textRange))
      location += length + 1
      if line.level == 0 {
        html += String(repeating: "</li></ul>", count: openLists)
        openLists = 0
        html += "<div>\(text.isEmpty ? "<br>" : text)</div>"
        continue
      }
      if line.level > openLists {
        html += String(repeating: "<ul><li>", count: line.level - openLists)
      } else {
        html += String(repeating: "</li></ul>", count: openLists - line.level) + "</li><li>"
      }
      openLists = line.level
      html += text
    }
    return html + String(repeating: "</li></ul>", count: openLists)
  }

  private static func inline(_ text: NSAttributedString) -> String {
    var html = ""
    // The block never touches the stop pointer.
    unsafe text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length)) { value, range, _ in
      let traits = (value as? NSFont)?.fontDescriptor.symbolicTraits ?? []
      var run = escape(text.attributedSubstring(from: range).string)
      if traits.contains(.italic) { run = "<i>\(run)</i>" }
      if traits.contains(.bold) { run = "<b>\(run)</b>" }
      html += run
    }
    return html
  }

  private static func escape(_ text: String) -> String {
    text.replacingOccurrences(of: "&", with: "&amp;")
      .replacingOccurrences(of: "<", with: "&lt;")
      .replacingOccurrences(of: ">", with: "&gt;")
  }
}
