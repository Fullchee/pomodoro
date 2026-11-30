import Foundation

internal struct BusyAnswer: Decodable {
  private enum CodingKeys: String, CodingKey {
    case busy
    case status
  }

  internal var status: String
  internal var busy: [BusyInterval]

  /// The Worker leaves out `busy` when the calendar couldn't be read.
  internal init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    status = try container.decode(String.self, forKey: .status)
    busy = try container.decodeIfPresent([BusyInterval].self, forKey: .busy) ?? []
  }
}
