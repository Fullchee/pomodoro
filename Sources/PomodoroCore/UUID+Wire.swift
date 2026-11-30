import Foundation

extension UUID {
  internal var wireID: String {
    uuidString.lowercased()
  }
}
