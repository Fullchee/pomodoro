import Foundation

/// The body of `POST api/pomodoro/sections/mac`.
internal struct WireEdits: Encodable {
  internal var device: String
  internal var saved: [WireSection]
  internal var deleted: [String]

  internal init(_ edits: [SectionEdit], device: String) {
    self.device = device
    saved = edits.compactMap { edit in
      guard case .saved(let section, let planID) = edit else {
        return nil
      }
      return WireSection(section, planID: planID)
    }
    deleted = edits.compactMap { edit in
      guard case .deleted(let clientID) = edit else {
        return nil
      }
      return clientID
    }
  }
}
