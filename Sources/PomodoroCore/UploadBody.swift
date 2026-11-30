import Foundation

internal struct UploadBody: Encodable {
  internal var device: String
  internal var sections: [WireSection]
  internal var events: [WireEvent]
}
