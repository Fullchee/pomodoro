import CryptoKit
public import Foundation
import SQLite3
import Synchronization

/// Append-only SQLite log, root-owned and readable by me.
///
/// Every `unsafe` below is a SQLite C call on the handle this class opens in init and closes in deinit.
/// SQL triggers refuse updates and deletes, and each row hashes the one before, so an edit by hand breaks the chain.
public final class TamperLog: Sendable {
  // The handle is only touched inside the mutex and lives until deinit closes it.
  @safe
  private struct Connection: @unchecked Sendable {
    let handle: OpaquePointer
  }

  private struct Row {
    /// The stored text, hashed as written.
    var at: String
    var record: TamperRecord
    /// The stored tamper penalty, hashed as written: 0 in rows written since breaks became fixed.
    var penaltyMinutes: Int
    var previousHash: String
    var hash: String
  }

  /// Positions in the column lists of the INSERT and SELECT below.
  ///
  /// SQLite reads result columns from 0 but binds parameters from 1.
  private enum Column: Int32 {
    case at
    case trigger
    case detail
    case counted
    case penaltyMinutes
    case previousHash
    case hash

    var parameter: Int32 { rawValue + 1 }
  }

  /// The log's file name in the daemon's folder.
  public static let fileName = "tamper.sqlite"

  // SQLITE_TRANSIENT is a C macro Swift cannot import: the sentinel -1 tells SQLite to copy the bound text.
  private static let transient = unsafe unsafeBitCast(-1, to: sqlite3_destructor_type.self)

  private static let format = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

  /// Bytes print as two hex digits.
  private static let hexRadix: UInt8 = 16
  /// New rows store and hash this; the column stays so rows written before breaks became fixed still verify.
  private static let retiredPenaltyMinutes = 0

  private let connection: Mutex<Connection>

  /// Opens or creates the log at the given URL.
  public init(url: URL) throws(TamperLogError) {
    var handle: OpaquePointer?
    let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
    guard unsafe sqlite3_open_v2(url.path, &handle, flags, nil) == SQLITE_OK, let opened = unsafe handle else {
      let message = unsafe handle.map { unsafe String(cString: sqlite3_errmsg($0)) } ?? "out of memory"
      unsafe sqlite3_close(handle)
      throw .sqlite(message)
    }
    connection = unsafe Mutex(Connection(handle: opened))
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
      """
    )
    // Readable by me, so I can see what the holder sees.
    try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
  }

  private static func timestamp(_ date: Date) -> String {
    date.formatted(format)
  }

  /// A row edited by hand can hold any text; it still reads, and the chain check reports it.
  private static func date(_ text: String) -> Date {
    (try? format.parse(text)) ?? .distantPast
  }

  private static func hex(_ byte: UInt8) -> String {
    let digits = String(byte, radix: Int(hexRadix))
    return byte < hexRadix ? "0" + digits : digits
  }

  internal static func hash(previous: String, at: String, record: TamperRecord, penaltyMinutes: Int) -> String {
    let fields = [previous, at, "\(record.trigger)", record.detail, "\(record.counted)", "\(penaltyMinutes)"]
    return SHA256.hash(data: Data(fields.joined(separator: "\u{1F}").utf8)).map(Self.hex).joined()
  }

  /// Appends a record, chained to the hash of the row before.
  public func append(_ record: TamperRecord) throws(TamperLogError) {
    let previous = try rows().last?.hash ?? ""
    let at = Self.timestamp(record.at)
    let hash = Self.hash(previous: previous, at: at, record: record, penaltyMinutes: Self.retiredPenaltyMinutes)
    try unsafe withStatement(
      """
      INSERT INTO tamper_events (at, trigger, detail, counted, penalty_minutes, prev_hash, hash) \
      VALUES (?,?,?,?,?,?,?)
      """
    ) { statement in
      unsafe sqlite3_bind_text(statement, Column.at.parameter, at, -1, Self.transient)
      unsafe sqlite3_bind_int(statement, Column.trigger.parameter, Int32(record.trigger))
      unsafe sqlite3_bind_text(statement, Column.detail.parameter, record.detail, -1, Self.transient)
      unsafe sqlite3_bind_int(statement, Column.counted.parameter, record.counted ? 1 : 0)
      unsafe sqlite3_bind_int(statement, Column.penaltyMinutes.parameter, Int32(Self.retiredPenaltyMinutes))
      unsafe sqlite3_bind_text(statement, Column.previousHash.parameter, previous, -1, Self.transient)
      unsafe sqlite3_bind_text(statement, Column.hash.parameter, hash, -1, Self.transient)
      return unsafe sqlite3_step(statement) == SQLITE_DONE
    }
  }

  /// Every record, oldest first.
  public func records() throws(TamperLogError) -> [TamperRecord] {
    try rows().map(\.record)
  }

  /// false when a row was edited, removed or reordered since it was written.
  public func chainIsIntact() throws(TamperLogError) -> Bool {
    var previous = ""
    for row in try rows() {
      guard row.previousHash == previous,
        row.hash == Self.hash(previous: previous, at: row.at, record: row.record, penaltyMinutes: row.penaltyMinutes)
      else { return false }
      previous = row.hash
    }
    return true
  }

  /// Runs raw SQL; tests use it to prove the triggers refuse edits.
  internal func execute(_ sql: String) throws(TamperLogError) {
    try connection.withLock { connection throws(TamperLogError) in
      var error: UnsafeMutablePointer<CChar>?
      guard unsafe sqlite3_exec(connection.handle, sql, nil, nil, &error) == SQLITE_OK else {
        let message = unsafe error.map { unsafe String(cString: $0) } ?? "unknown error"
        unsafe sqlite3_free(error)
        throw .sqlite(message)
      }
    }
  }

  private func rows() throws(TamperLogError) -> [Row] {
    var rows: [Row] = []
    try unsafe withStatement(
      "SELECT at, trigger, detail, counted, penalty_minutes, prev_hash, hash FROM tamper_events ORDER BY id"
    ) { statement in
      while true {
        switch unsafe sqlite3_step(statement) {
        case SQLITE_ROW:
          let text = { (column: Column) in unsafe String(cString: sqlite3_column_text(statement, column.rawValue)) }
          let record = TamperRecord(
            at: Self.date(text(.at)),
            trigger: Int(unsafe sqlite3_column_int(statement, Column.trigger.rawValue)),
            detail: text(.detail),
            counted: unsafe sqlite3_column_int(statement, Column.counted.rawValue) != 0
          )
          rows.append(
            Row(
              at: text(.at),
              record: record,
              penaltyMinutes: Int(unsafe sqlite3_column_int(statement, Column.penaltyMinutes.rawValue)),
              previousHash: text(.previousHash),
              hash: text(.hash)
            )
          )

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
    try connection.withLock { connection throws(TamperLogError) in
      var statement: OpaquePointer?
      guard unsafe sqlite3_prepare_v2(connection.handle, sql, -1, &statement, nil) == SQLITE_OK,
        let prepared = unsafe statement
      else {
        throw .sqlite(unsafe String(cString: sqlite3_errmsg(connection.handle)))
      }
      defer { unsafe sqlite3_finalize(prepared) }
      guard unsafe body(prepared) else { throw .sqlite(unsafe String(cString: sqlite3_errmsg(connection.handle))) }
    }
  }

  deinit {
    connection.withLock { _ = unsafe sqlite3_close($0.handle) }
  }
}
