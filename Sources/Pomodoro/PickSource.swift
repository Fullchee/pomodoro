import PomodoroCore

/// A list the break lock offers intentions from, such as Jira tickets or Todoist tasks.
@MainActor
internal protocol PickSource: AnyObject {
  /// The service's name, shown as the list's heading.
  var name: String { get }
  /// What the list says when it is connected but empty.
  var emptyMessage: String { get }
  var isConnected: Bool { get }
  var intentions: [String] { get }
  /// Why the last read failed, or nil after a good one.
  var problem: TaskSourceError? { get }
}
