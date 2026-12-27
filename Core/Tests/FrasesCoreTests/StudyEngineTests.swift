import Foundation
import Testing
@testable import FrasesCore

/// A small deck in a temporary folder, a clock the test controls, and a way to restart the app.
@MainActor
final class Bench {
    let folder: URL
    let deckFile: URL
    let calendar = StudyCalendar(timeZone: .gmt)
    var time = Date(timeIntervalSince1970: 1_800_000_000) // 08:00 on a study day
    private(set) var engine: StudyEngine!

    init(cards: Int) throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "frases-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        deckFile = folder.appending(path: "deck.sqlite")
        let database = try Database(deckFile, readOnly: false)
        try database.execute("""
            CREATE TABLE card (id INTEGER PRIMARY KEY, position INTEGER, spanish TEXT, english TEXT, difficulty INTEGER);
            CREATE TABLE audio (card_id INTEGER PRIMARY KEY, mp3 BLOB);
            """)
        try database.transaction {
            for n in 0..<cards {
                try database.run("INSERT INTO card VALUES (?, ?, ?, ?, ?)", .int(Int64(1000 + n)), .int(Int64(n)), .text("Es ⟦\(n)⟧."), .text("It's \(n)."), .int(Int64(n * 10)))
                try database.run("INSERT INTO audio VALUES (?, ?)", .int(Int64(1000 + n)), .text("mp3-\(n)"))
            }
        }
        try restart()
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    func restart() throws {
        engine = nil
        engine = try StudyEngine(deck: Deck(file: deckFile), progressFile: folder.appending(path: "Data/progress.sqlite"), calendar: calendar) { [unowned self] in time }
        try engine.advance()
    }

    func answer(_ rating: Rating) throws {
        time += 8
        try engine.answer(rating, seconds: 8)
    }

    func nextDay(_ days: Double = 1) throws {
        time += 86400 * days
        try engine.advance()
    }

    /// Studies until nothing is left today.
    func finishDay(_ rating: () -> Rating = { .good }) throws {
        var answers = 0
        while engine.current != nil {
            try answer(rating())
            answers += 1
            try #require(answers < 5000, "today's cards never run out")
        }
    }

    func change(_ edit: (inout StudySettings) -> Void) throws {
        var settings = engine.settings
        edit(&settings)
        try engine.change(settings)
        try engine.advance()
    }
}

@MainActor
struct StudyEngineTests {
    @Test func newCardsStartWithTheEasiest() throws {
        let bench = try Bench(cards: 50)
        var seen: [Int] = []
        while let card = bench.engine.current, seen.count < 20 {
            seen.append(card.position)
            try bench.answer(.easy)
        }
        #expect(seen == Array(0..<20))
        #expect(bench.engine.current == nil)
        #expect(bench.engine.today.new == 20)
    }

    /// Two months of imperfect study, restarting the app every day.
    @Test func sixtyDaysOfStudyLoseNothing() throws {
        let bench = try Bench(cards: 2000)
        var random = SplitMix(state: 42)
        var introduced = 0
        for _ in 0..<60 {
            let planned = bench.engine.remaining
            #expect(planned.new == 20)
            try bench.finishDay { [.again, .hard, .good, .good, .good, .good, .easy].randomElement(using: &random)! }

            let engine = bench.engine!
            introduced += 20
            #expect(engine.today.new == 20)
            #expect(engine.today.due == planned.due, "every card that was due came up once")
            #expect(engine.remaining.total == 0)
            #expect(engine.progress.count == introduced)
            for (_, card) in engine.progress {
                guard case .day(let day) = card.due else { Issue.record("a card is stuck in learning"); continue }
                #expect(day > engine.today.day)
            }
            #expect(Set(engine.progress.keys) == Set(engine.deck.cards.prefix(introduced).map(\.id)))

            let before = engine.progress
            try bench.restart()
            #expect(bench.engine.progress == before)
            #expect(bench.engine.current == nil)
            // Skip a day now and then.
            try bench.nextDay(Int.random(in: 0..<8, using: &random) == 0 ? 3 : 1)
        }
    }

    @Test func forgottenCardsComeBackWithinMinutes() throws {
        let bench = try Bench(cards: 30)
        let first = try #require(bench.engine.current)
        try bench.answer(.again)
        #expect(bench.engine.current != first)
        #expect(bench.engine.remaining.learning == 1)
        bench.time += 60
        try bench.engine.advance()
        #expect(bench.engine.current == first)
    }

    @Test func theLastFewCardsDoNotRepeatBackToBack() throws {
        let bench = try Bench(cards: 2)
        let first = try #require(bench.engine.current)
        try bench.answer(.good)
        let second = try #require(bench.engine.current)
        try bench.answer(.again)
        #expect(bench.engine.current == first)
        try bench.answer(.again)
        #expect(bench.engine.current == second)
    }

    @Test func newCardsAreSpreadAmongDueOnes() throws {
        let bench = try Bench(cards: 200)
        try bench.change { $0.newPerDay = 40 }
        try bench.finishDay { .good }
        while bench.engine.remaining.due < 30 { try bench.nextDay() }
        try bench.change { $0.newPerDay = 10 }
        let dueAtStart = bench.engine.remaining.due
        var newAt: [Int] = [], count = 0
        while let card = bench.engine.current, bench.engine.remaining.due > 0 {
            if bench.engine.progress[card.id] == nil { newAt.append(count) }
            count += 1
            try bench.answer(.easy)
        }
        #expect(newAt.count == 10)
        #expect(newAt.last! > dueAtStart * 3 / 4, "\(newAt) of \(count)")
        #expect(zip(newAt, newAt.dropFirst()).allSatisfy { $1 - $0 >= 2 }, "\(newAt)")
    }

    @Test func undoRestoresEverythingEvenAfterARestart() throws {
        let bench = try Bench(cards: 30)
        for rating in [Rating.good, .again, .easy, .hard] { try bench.answer(rating) }
        let (progress, today, remaining, card) = (bench.engine.progress, bench.engine.today, bench.engine.remaining, bench.engine.current)
        for rating in Rating.allCases {
            try bench.answer(rating)
            try bench.engine.undo()
            #expect(bench.engine.progress == progress)
            #expect(bench.engine.today == today)
            #expect(bench.engine.remaining == remaining)
            #expect(bench.engine.current == card)
        }
        while bench.engine.canUndo { try bench.engine.undo() }
        #expect(bench.engine.progress.isEmpty)
        #expect(bench.engine.current?.position == 0)
        try bench.restart()
        #expect(bench.engine.progress.isEmpty && bench.engine.today.answers == 0)
    }

    @Test func suspendedCardsStayAwayUntilBroughtBack() throws {
        let bench = try Bench(cards: 5)
        let unwanted = try #require(bench.engine.current)
        try bench.engine.suspendCurrent()
        #expect(bench.engine.current != unwanted)
        try bench.restart()
        #expect(bench.engine.status(of: unwanted) == .suspended)
        for _ in 0..<40 {
            try bench.finishDay { #expect(bench.engine.current != unwanted); return .good }
            try bench.nextDay()
        }
        try bench.engine.setSuspended(false, unwanted)
        try bench.engine.advance()
        #expect(bench.engine.status(of: unwanted) == .unseen)
        #expect(bench.engine.remaining.new == 1)

        try bench.engine.advance()
        let next = try #require(bench.engine.current)
        try bench.engine.suspendCurrent()
        try bench.engine.undo()
        #expect(bench.engine.current == next && bench.engine.suspended.isEmpty)
    }

    @Test func learnMoreAddsToTodayOnly() throws {
        let bench = try Bench(cards: 200)
        try bench.finishDay()
        #expect(bench.engine.remaining.new == 0)
        try bench.engine.learnMore(10)
        #expect(bench.engine.remaining.new == 10)
        try bench.answer(.easy)
        try bench.engine.learnMore(10)
        #expect(bench.engine.remaining.new == 19)
        try bench.finishDay()
        #expect(bench.engine.today.new == 40)
        try bench.nextDay()
        #expect(bench.engine.remaining.new == 20)
    }

    @Test func startingDifficultySkipsCommonWords() throws {
        let bench = try Bench(cards: 100)
        try bench.change { $0.startingDifficulty = 500 }
        #expect(bench.engine.current?.difficulty == 500)
        try bench.restart()
        #expect(bench.engine.current?.difficulty == 500)
        try bench.change { $0.startingDifficulty = 999_999 }
        #expect(bench.engine.current == nil && bench.engine.remaining.total == 0)
    }

    @Test func studyingPastMidnightIsTheSameDay() throws {
        let bench = try Bench(cards: 100)
        bench.time += 15 * 3600 // 23:00
        try bench.finishDay()
        bench.time += 3 * 3600 // 02:00
        try bench.engine.advance()
        #expect(bench.engine.current == nil)
        bench.time += 3 * 3600 // 05:00
        try bench.engine.advance()
        #expect(bench.engine.remaining.new == 20)
    }

    @Test func buttonsShowTheWaitYouGet() throws {
        let bench = try Bench(cards: 30)
        let card = try #require(bench.engine.current)
        let waits = bench.engine.outcomes(for: card).mapValues { bench.engine.wait(until: $0.due) }
        #expect(waits[.again] == "1 min" && waits[.hard] == "6 min" && waits[.good] == "10 min")
        // About 8 days, spread by a day or two so that cards learned together don't return together.
        #expect(["6 days", "7 days", "8 days", "9 days", "10 days"].contains(waits[.easy]))
        let expected = bench.engine.outcomes(for: card)[.easy]!.due
        try bench.answer(.easy)
        #expect(bench.engine.progress[card.id]?.due == expected)
    }

    @Test func totalsAndForecastAddUp() throws {
        let bench = try Bench(cards: 300)
        for _ in 0..<10 {
            try bench.finishDay()
            try bench.nextDay()
        }
        let totals = try bench.engine.totals(lastDays: 14)
        #expect(totals.count == 14 && totals.last?.answers == 0 && totals.first?.answers == 0)
        #expect(totals.map(\.new).reduce(0, +) == 200)
        #expect(totals.map(\.remembered) == totals.map(\.due))
        let forecast = bench.engine.forecast(days: 400)
        #expect(forecast[0] == bench.engine.remaining.due + bench.engine.remaining.learning)
        #expect(forecast.reduce(0, +) == bench.engine.progress.count)
        #expect(bench.engine.stages.seen == 200 && bench.engine.stages.learning == 0 && bench.engine.stages.known > 0)
        let card = bench.engine.deck.cards[0]
        #expect(try bench.engine.reviews(of: card).count == bench.engine.progress[card.id]?.reviews)
    }

    @Test func settingsFromAnOlderVersionStillLoad() throws {
        let old = try JSONDecoder().decode(StudySettings.self, from: Data(#"{"newPerDay": 7}"#.utf8))
        #expect(old.newPerDay == 7 && old.retention == 0.9 && old.playsAutomatically)
    }
}

struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 1
        return Scheduler.scrambled(state, 0)
    }
}
