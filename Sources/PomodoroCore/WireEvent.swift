import Foundation

internal struct WireEvent: Encodable {
  internal var clientId: String
  internal var at: Date
  internal var type: String
  internal var detail: String

  internal init(_ event: JournalEvent) {
    clientId = event.clientID.wireID
    at = event.at
    type = event.type
    detail = JournalCall.clip(event.detail, JournalCall.maxDetail)
  }
}
