import Foundation

/// Finds sentences by words in the Spanish or the English, ignoring accents and capitals.
public struct SearchIndex: Sendable {
    private struct Entry {
        let card: Card
        let text: String
        let hidden: [String]
    }

    private let entries: [Entry]

    public init(_ cards: [Card]) {
        entries = cards.map { card in
            Entry(
                card: card,
                text: Self.folded(card.spanish.sentence + "\n" + card.english),
                hidden: card.spanish.parts.compactMap { if case .hidden(let word) = $0 { Self.folded(word) } else { nil } })
        }
    }

    /// Cards containing every word of the query. The card that teaches exactly that word comes first.
    public func cards(matching query: String) -> [Card] {
        let words = Self.folded(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return entries.map(\.card) }
        let found = entries.filter { entry in words.allSatisfy(entry.text.contains) }
        let teaching = found.filter { $0.hidden.contains(words.joined(separator: " ")) }
        guard !teaching.isEmpty else { return found.map(\.card) }
        let first = Set(teaching.map(\.card.id))
        return teaching.map(\.card) + found.lazy.map(\.card).filter { !first.contains($0.id) }
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    }
}
