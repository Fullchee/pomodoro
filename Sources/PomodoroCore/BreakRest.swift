/// What the app keeps about the rest phase of a Break: whether "Rest" was pressed, and what the calm screen suggests.
internal struct BreakRest: Equatable, Sendable {
  private static let suggestions = [
    "A good time to stand up", "A good time to look outside", "A good time to drink some water",
  ]

  /// "Rest" was pressed in this Break.
  internal private(set) var isStarted = false
  private var suggestionIndex = 0

  /// The same one for a whole Break.
  internal var suggestion: String { Self.suggestions[suggestionIndex] }

  internal mutating func start() {
    isStarted = true
  }

  /// Readies the next Break, with the next suggestion.
  internal mutating func breakEnded() {
    isStarted = false
    suggestionIndex = (suggestionIndex + 1) % Self.suggestions.count
  }
}
