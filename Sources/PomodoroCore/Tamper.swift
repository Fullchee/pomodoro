import CryptoKit
public import Foundation
import SQLite3
import Synchronization

/// Tamper events the daemon detects itself. Triggers 2, 3 and 9 also reach the holder as missed healthchecks pings.
public enum Tamper: Codable, Equatable, Sendable {
  case appGoneDuringBreak
  case helperRemoved(path: String)
  case appRemoved(path: String)
  case clockChanged(seconds: Int)
  case timeZoneChanged(from: String, to: String)
  case restartDuringBreak
  case lockEscaped(reason: String)
  case selfTestFailed([String])
  case wrongPassword(times: Int)
  case networkBlocked(failedPings: Int)
  case configLost

  /// The trigger number in the spec's tamper table.
  public var trigger: Int {
    switch self {
    case .appGoneDuringBreak: 1
    case .helperRemoved: 2
    case .appRemoved: 3
    case .clockChanged, .timeZoneChanged: 4
    case .restartDuringBreak: 5
    case .lockEscaped: 6
    case .selfTestFailed: 7
    case .wrongPassword: 8
    case .networkBlocked: 9
    case .configLost: 10
    }
  }

  /// The Journal event type is `tamper-<slug>`.
  public var slug: String {
    switch self {
    case .appGoneDuringBreak: "app-killed"
    case .helperRemoved: "helper-removed"
    case .appRemoved: "app-removed"
    case .clockChanged: "clock-changed"
    case .timeZoneChanged: "time-zone-changed"
    case .restartDuringBreak: "restart-during-break"
    case .lockEscaped: "lock-escaped"
    case .selfTestFailed: "self-test-failed"
    case .wrongPassword: "wrong-password"
    case .networkBlocked: "network-blocked"
    case .configLost: "config-lost"
    }
  }

  /// One line for the log and the holder's push.
  public var summary: String {
    switch self {
    case .appGoneDuringBreak: "The lock app quit or was killed during a break."
    case .helperRemoved(let path): "A Pomodoro helper file was removed: \(path)."
    case .appRemoved(let path): "The Pomodoro app was removed: \(path)."
    case .clockChanged(let seconds): "The clock was moved by \(seconds) s."
    case .timeZoneChanged(let from, let to): "The time zone changed from \(from) to \(to)."
    case .restartDuringBreak: "The Mac restarted or shut down during a break."
    case .lockEscaped(let reason): "The lock was escaped: \(reason)."
    case .selfTestFailed(let failures): "The lock self-test failed: \(failures.joined(separator: "; "))."
    case .wrongPassword(let times): "Wrong settings password \(times) times in a row."
    case .networkBlocked(let failed): "\(failed) healthchecks pings failed while the Mac was online."
    case .configLost: "The settings file is missing or unreadable after a password was set; settings are locked."
    }
  }
}

public struct TamperRecord: Equatable, Sendable {
  public var at: Date
  public var trigger: Int
  public var detail: String
  /// false for a repeat inside a burst: logged, but no penalty or push.
  public var counted: Bool
  /// The penalty waiting for the next break after this event.
  public var penaltyMinutes: Int

  public init(at: Date, trigger: Int, detail: String, counted: Bool, penaltyMinutes: Int) {
    self.at = at
    self.trigger = trigger
    self.detail = detail
    self.counted = counted
    self.penaltyMinutes = penaltyMinutes
  }
}

public enum TamperLogError: Error, Equatable {
  case sqlite(String)
}

/// Append-only SQLite log, root-owned and readable by me.
/// Every `unsafe` below is a SQLite C call on the handle this class opens in init and closes in deinit. SQL triggers refuse updates and deletes,
/// and each row hashes the one before, so an edit by hand breaks the chain.
public final class TamperLog: Sendable {
  public static let fileName = "tamper.sqlite"

  // The handle is only touched inside the mutex and lives until deinit closes it.
  @safe private struct Connection: @unchecked Sendable {
    let handle: OpaquePointer
  }

  private let connection: Mutex<Connection>

  public init(url: URL) throws(TamperLogError) {
    var handle: OpaquePointer?
    let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
    guard unsafe sqlite3_open_v2(url.path, &handle, flags, nil) == SQLITE_OK, let handle = unsafe handle else {
      let message = unsafe handle.map { unsafe String(cString: sqlite3_errmsg($0)) } ?? "out of memory"
      unsafe sqlite3_close(handle)
      throw .sqlite(message)
    }
    connection = unsafe Mutex(Connection(handle: handle))
    try execute(
      """
      CREATE TABLE IF NOT EXISTS tamper_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        at TEXT NOT NULL,
        trigger INTEGER NOT NULL,
        detail TEXT NOT NULL,
        counted INTEGER NOT NULL,
        penalty_minutes INTEGER NOT NULL,
        prev_hash TEXT NOT NULL,
        hash TEXT NOT NULL
      );
      CREATE TRIGGER IF NOT EXISTS tamper_events_no_update BEFORE UPDATE ON tamper_events
        BEGIN SELECT RAISE(ABORT, 'tamper log is append-only'); END;
      CREATE TRIGGER IF NOT EXISTS tamper_events_no_delete BEFORE DELETE ON tamper_events
        BEGIN SELECT RAISE(ABORT, 'tamper log is append-only'); END;
      """)
    // Readable by me, so I can see what the holder sees.
    try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
  }

  deinit {
    connection.withLock { _ = unsafe sqlite3_close($0.handle) }
  }

  public func append(_ record: TamperRecord) throws(TamperLogError) {
    let previous = try rows().last?.hash ?? ""
    let at = Self.timestamp(record.at)
    let hash = Self.hash(previous: previous, at: at, record: record)
    try unsafe withStatement(
      "INSERT INTO tamper_events (at, trigger, detail, counted, penalty_minutes, prev_hash, hash) VALUES (?,?,?,?,?,?,?)"
    ) { statement in
      unsafe sqlite3_bind_text(statement, 1, at, -1, Self.transient)
      unsafe sqlite3_bind_int(statement, 2, Int32(record.trigger))
      unsafe sqlite3_bind_text(statement, 3, record.detail, -1, Self.transient)
      unsafe sqlite3_bind_int(statement, 4, record.counted ? 1 : 0)
      unsafe sqlite3_bind_int(statement, 5, Int32(record.penaltyMinutes))
      unsafe sqlite3_bind_text(statement, 6, previous, -1, Self.transient)
      unsafe sqlite3_bind_text(statement, 7, hash, -1, Self.transient)
      return unsafe sqlite3_step(statement) == SQLITE_DONE
    }
  }

  public func records() throws(TamperLogError) -> [TamperRecord] {
    try rows().map(\.record)
  }

  /// false when a row was edited, removed or reordered since it was written.
  public func chainIsIntact() throws(TamperLogError) -> Bool {
    var previous = ""
    for row in try rows() {
      guard row.previousHash == previous,
        row.hash == Self.hash(previous: previous, at: row.at, record: row.record)
      else { return false }
      previous = row.hash
    }
    return true
  }

  /// Runs raw SQL; tests use it to prove the triggers refuse edits.
  func execute(_ sql: String) throws(TamperLogError) {
    try connection.withLock { (connection) throws(TamperLogError) in
      var error: UnsafeMutablePointer<CChar>?
      guard unsafe sqlite3_exec(connection.handle, sql, nil, nil, &error) == SQLITE_OK else {
        let message = unsafe error.map { unsafe String(cString: $0) } ?? "unknown error"
        unsafe sqlite3_free(error)
        throw .sqlite(message)
      }
    }
  }

  private struct Row {
    /// The stored text, hashed as written.
    var at: String
    var record: TamperRecord
    var previousHash: String
    var hash: String
  }

  private func rows() throws(TamperLogError) -> [Row] {
    var rows: [Row] = []
    try unsafe withStatement(
      "SELECT at, trigger, detail, counted, penalty_minutes, prev_hash, hash FROM tamper_events ORDER BY id"
    ) { statement in
      while true {
        switch unsafe sqlite3_step(statement) {
        case SQLITE_ROW:
          let text = { (column: Int32) in unsafe String(cString: sqlite3_column_text(statement, column)) }
          let record = TamperRecord(
            at: Self.date(text(0)), trigger: Int(unsafe sqlite3_column_int(statement, 1)), detail: text(2),
            counted: unsafe sqlite3_column_int(statement, 3) != 0,
            penaltyMinutes: Int(unsafe sqlite3_column_int(statement, 4)))
          rows.append(Row(at: text(0), record: record, previousHash: text(5), hash: text(6)))
        case SQLITE_DONE:
          return true
        default:
          return false
        }
      }
    }
    return rows
  }

  private func withStatement(_ sql: String, _ body: (OpaquePointer) -> Bool) throws(TamperLogError) {
    try connection.withLock { (connection) throws(TamperLogError) in
      var statement: OpaquePointer?
      guard unsafe sqlite3_prepare_v2(connection.handle, sql, -1, &statement, nil) == SQLITE_OK,
        let statement = unsafe statement
      else {
        throw .sqlite(unsafe String(cString: sqlite3_errmsg(connection.handle)))
      }
      defer { unsafe sqlite3_finalize(statement) }
      guard unsafe body(statement) else { throw .sqlite(unsafe String(cString: sqlite3_errmsg(connection.handle))) }
    }
  }

  // SQLITE_TRANSIENT is a C macro Swift cannot import: the sentinel -1 tells SQLite to copy the bound text.
  private static let transient = unsafe unsafeBitCast(-1, to: sqlite3_destructor_type.self)

  private static let format = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

  private static func timestamp(_ date: Date) -> String {
    date.formatted(format)
  }

  /// A row edited by hand can hold any text; it still reads, and the chain check reports it.
  private static func date(_ text: String) -> Date {
    (try? format.parse(text)) ?? .distantPast
  }

  private static func hex(_ byte: UInt8) -> String {
    let digits = String(byte, radix: 16)
    return byte < 0x10 ? "0" + digits : digits
  }

  private static func hash(previous: String, at: String, record: TamperRecord) -> String {
    let fields = [previous, at, "\(record.trigger)", record.detail, "\(record.counted)", "\(record.penaltyMinutes)"]
    return SHA256.hash(data: Data(fields.joined(separator: "\u{1F}").utf8)).map(Self.hex).joined()
  }
}
