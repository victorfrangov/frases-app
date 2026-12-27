import Foundation
import Testing
@testable import FrasesCore

struct DeckTests {
    private static let shipped = URL(filePath: #filePath).appending(path: "../../../../App/Resources/deck.sqlite").standardized

    @Test func hidesEveryCopyOfTheWord() {
        let one = Cloze(marked: "Te ⟦pasaste⟧ una luz roja.")
        #expect(one.parts == [.shown("Te "), .hidden("pasaste"), .shown(" una luz roja.")])
        #expect(one.sentence == "Te pasaste una luz roja.")
        let two = Cloze(marked: "⟦Mires⟧ como lo ⟦mires⟧, es un problema.")
        #expect(two.sentence(blank: "…") == "… como lo …, es un problema.")
        #expect(Cloze(marked: "Hola").parts == [.shown("Hola")])
    }

    @Test(.enabled(if: FileManager.default.fileExists(atPath: shipped.path))) func theRealDeckIsComplete() throws {
        let deck = try Deck(file: Self.shipped)
        #expect(deck.cards.count == 9263)
        #expect(deck.cards.map(\.position) == Array(0..<9263))
        #expect(deck.cards.map(\.difficulty) == deck.cards.map(\.difficulty).sorted())
        for card in deck.cards {
            #expect(card.spanish.parts.contains { if case .hidden(let word) = $0 { !word.isEmpty } else { false } })
            #expect(!card.spanish.sentence.contains { "⟦⟧{}<>".contains($0) })
        }
        for card in deck.cards.filter({ $0.position % 97 == 0 }) { #expect(try deck.recording(of: card).count > 1000) }
    }

    /// On a phone the app's own files can't be written to, unlike in the simulator.
    @Test @MainActor func opensFromAFolderItCannotWriteTo() throws {
        let bench = try Bench(cards: 3)
        let locked = bench.folder.appending(path: "locked folder") // the space checks the file address is escaped
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        let file = locked.appending(path: "deck.sqlite")
        try FileManager.default.copyItem(at: bench.deckFile, to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: file.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }
        let deck = try Deck(file: file)
        #expect(deck.cards.count == 3)
        #expect(try deck.recording(of: deck.cards[2]) == Data("mp3-2".utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: locked.path) == ["deck.sqlite"])
    }

    @Test func waitsReadNaturally() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let days = [1: "1 day", 8: "8 days", 30: "30 days", 31: "1 month", 70: "2.3 months", 330: "11 months", 365: "1 year", 800: "2.2 years"]
        for (day, text) in days { #expect(Wait.text(.day(100 + day), now: now, today: 100) == text) }
        #expect(Wait.text(.time(now + 330), now: now, today: 100) == "6 min")
        #expect(Wait.text(.time(now - 330), now: now, today: 100) == "now")
        #expect(Wait.text(.day(97), now: now, today: 100) == "today")
    }

    @Test func searchIgnoresAccentsAndPutsTheTaughtWordFirst() {
        let sentences = [("Está ⟦aquí⟧.", "It's here."), ("El ⟦niño⟧ está bien.", "The boy is fine."), ("¿⟦Está⟧ bien?", "Is it OK?")]
        let index = SearchIndex(sentences.enumerated().map { place, text in
            Card(id: Int64(place), position: place, spanish: Cloze(marked: text.0), english: text.1, difficulty: place)
        })
        #expect(index.cards(matching: "esta").map(\.position) == [2, 0, 1])
        #expect(index.cards(matching: "NINO").map(\.position) == [1])
        #expect(index.cards(matching: "bien está").map(\.position) == [1, 2])
        #expect(index.cards(matching: " boy ").map(\.position) == [1])
        #expect(index.cards(matching: "  ").count == 3)
        #expect(index.cards(matching: "perro").isEmpty)
    }
}
