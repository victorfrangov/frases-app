import Foundation

/// The 9,263 sentences and their recordings, read from the file made by tools/build_deck.py.
public final class Deck {
    /// Easiest first.
    public let cards: [Card]
    private let index: [Int64: Int]
    private let database: Database

    public init(file: URL) throws {
        database = try Database(file, readOnly: true)
        cards = try database.rows("SELECT id, position, spanish, english, difficulty FROM card ORDER BY position") {
            Card(id: $0.id(0), position: $0.int(1), spanish: Cloze(marked: $0.text(2)), english: $0.text(3), difficulty: $0.int(4))
        }
        index = Dictionary(uniqueKeysWithValues: cards.enumerated().map { ($1.id, $0) })
    }

    public subscript(id: Int64) -> Card? { index[id].map { cards[$0] } }

    /// The MP3 of a native speaker reading the sentence.
    public func recording(of card: Card) throws -> Data {
        guard let mp3 = try database.rows("SELECT mp3 FROM audio WHERE card_id = ?", .int(card.id), read: { $0.data(0) }).first else {
            throw DatabaseError(description: "No recording for card \(card.id)")
        }
        return mp3
    }
}
