import CryptoKit
public import Foundation
import SQLite3
import Synchronization

/// One row of the tamper log.
public struct TamperRecord: Equatable, Sendable {
  /// When the event happened.
  public var at: Date
  /// The tamper trigger number.
  public var trigger: Int
  /// More about the event.
  public var detail: String
  /// false for a repeat inside a burst: logged, but no push.
  public var counted: Bool

  /// Creates a record from its fields.
  public init(at: Date, trigger: Int, detail: String, counted: Bool) {
    self.at = at
    self.trigger = trigger
    self.detail = detail
    self.counted = counted
  }
}
