/// One sentence from the deck. It never changes; your progress on it is saved separately.
public struct Card: Identifiable, Hashable, Sendable {
    /// The note id from the original Anki deck.
    public let id: Int64
    /// Place in the deck, where 0 is the easiest sentence.
    public let position: Int
    public let spanish: Cloze
    public let english: String
    /// How common the sentence's rarest word is: 5 is the 5th most common Spanish word.
    public let difficulty: Int
}

/// A sentence with the word to recall hidden. A few sentences hide the same word twice.
public struct Cloze: Hashable, Sendable {
    public enum Part: Hashable, Sendable {
        case shown(String)
        case hidden(String)
    }

    public let parts: [Part]

    /// `marked` wraps each hidden word in ⟦ ⟧, as in "Te ⟦pasaste⟧ una luz roja."
    public init(marked: String) {
        var parts: [Part] = []
        var rest = marked[...]
        while let open = rest.firstIndex(of: "⟦"), let close = rest[open...].firstIndex(of: "⟧") {
            if open > rest.startIndex { parts.append(.shown(String(rest[..<open]))) }
            parts.append(.hidden(String(rest[rest.index(after: open)..<close])))
            rest = rest[rest.index(after: close)...]
        }
        if !rest.isEmpty { parts.append(.shown(String(rest))) }
        self.parts = parts
    }

    /// The whole sentence, nothing hidden.
    public var sentence: String { text { $0 } }

    /// The sentence with every hidden word swapped for `blank`.
    public func sentence(blank: String) -> String { text { _ in blank } }

    private func text(_ hidden: (String) -> String) -> String {
        parts.map { part in
            switch part {
            case .shown(let text): text
            case .hidden(let word): hidden(word)
            }
        }.joined()
    }
}
