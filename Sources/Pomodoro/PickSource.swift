/// A list the break lock offers intentions from, such as Jira tickets or Todoist tasks.
///
/// It decides which answer counts, so its lines never come from a replaced query or config.
@MainActor
internal protocol PickSource: AnyObject {
  /// The service's name, shown as the list's heading.
  var name: String { get }
  /// Whether a config is connected whose service can search.
  var canSearch: Bool { get }
  /// The answer to the current query, or a message saying why there is none.
  var lines: PickLines { get }
  /// Called after `lines` or `canSearch` may have changed.
  var onChange: () -> Void { get set }
  /// Shows the matches for `text` in place of the list; blank text shows the list again.
  func search(_ text: String)
}
