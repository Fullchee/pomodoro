import Foundation
import PomodoroCore
import Testing

internal struct JiraTicketTests {
  @Test(arguments: [
    ("DEV-12 Fix login", "DEV-12"), ("DEV-12", "DEV-12"), ("AB2_C-7: notes", "AB2_C-7"), ("Fix DEV-12", nil),
    ("dev-12 lowercase", nil), ("DEV-012 leading zero", nil), ("DEV-12x", nil),
    ("Write docs", nil),
  ])
  internal func keyIsReadFromTheStartOfTheLabel(label: String, key: String?) {
    #expect(JiraTicket.key(startingLabel: label) == key)
  }

  @Test
  internal func browseURLOpensTheIssueOnTheSite() throws {
    let site = try #require(URL(string: "https://example.atlassian.net"))
    let config = JiraConfig(site: site, email: "me@example.com", token: "t0k")
    #expect(config.browseURL(key: "DEV-12").absoluteString == "https://example.atlassian.net/browse/DEV-12")
  }
}
