/// What a list shows under its heading.
internal enum PickLines: Equatable {
  case message(String)
  case picks([String])

  /// What Return in the search field picks, or nil while a message shows.
  internal var topMatch: String? {
    guard case .picks(let picks) = self else {
      return nil
    }
    return picks.first
  }
}
