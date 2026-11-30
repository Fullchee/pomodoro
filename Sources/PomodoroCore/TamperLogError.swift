import CryptoKit
import Foundation
import SQLite3
import Synchronization

/// A tamper log failure.
public enum TamperLogError: Error, Equatable {
  case sqlite(String)
}
