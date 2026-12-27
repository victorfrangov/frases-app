import Foundation
import Testing
@testable import FrasesCore

struct FSRSTests {
    struct History: Decodable {
        struct Step: Decodable {
            let at: Double, rating: Int, phase: Int, step: Int, stability: Double, difficulty: Double, wait: Double
        }
        let retention: Double
        let reviews: [Step]
    }

    /// 400 cards' worth of answers recorded from py-fsrs by tools/record_fsrs_reviews.py.
    @Test func matchesTheReferenceScheduler() throws {
        let file = try #require(Bundle.module.url(forResource: "Fixtures/fsrs_reviews", withExtension: "json"))
        let histories = try JSONDecoder().decode([History].self, from: Data(contentsOf: file))
        let calendar = StudyCalendar(timeZone: .gmt)
        var checked = 0
        for history in histories {
            var scheduler = Scheduler(retention: history.retention, calendar: calendar)
            scheduler.spreadsIntervals = false
            var progress: CardProgress?
            for expected in history.reviews {
                let now = Date(timeIntervalSince1970: expected.at)
                let rating = try #require(Rating(rawValue: expected.rating))
                let actual = try #require(scheduler.outcomes(for: 1, progress, now: now)[rating])
                #expect(actual.phase.rawValue == expected.phase)
                #expect(actual.step == expected.step)
                #expect(abs(actual.memory.stability / expected.stability - 1) < 1e-9)
                #expect(abs(actual.memory.difficulty / expected.difficulty - 1) < 1e-9)
                switch actual.due {
                case .time(let due): #expect(due.timeIntervalSince(now) == expected.wait)
                case .day(let day): #expect(Double(day - calendar.day(of: now)) * 86400 == expected.wait)
                }
                progress = actual
                checked += 1
            }
        }
        #expect(checked == 4800)
    }

    @Test func aBetterAnswerAlwaysWaitsLonger() {
        let calendar = StudyCalendar(timeZone: .gmt)
        let scheduler = Scheduler(retention: 0.9, calendar: calendar)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let today = calendar.day(of: now)
        for card in Int64(1)...300 {
            for stability in [0.01, 0.5, 1, 2, 3, 7, 20, 100, 900, 30_000] {
                let last = now - 86400 * min(stability.rounded(.up), 400)
                let known = CardProgress(
                    phase: .review, step: 0, memory: Memory(stability: stability, difficulty: Double(card % 10) + 1),
                    due: .day(today), lastReviewed: last, reviews: 5, lapses: 0)
                let results = scheduler.outcomes(for: card, known, now: now)
                let days = [Rating.hard, .good, .easy].map { rating -> Int in
                    if case .day(let day) = results[rating]!.due { day - today } else { -1 }
                }
                #expect(days[0] >= 1 && days[0] < days[1] && days[1] < days[2], "\(days)")
                #expect(results[.again]!.due == .time(now + 600))
                #expect(results[.again]!.lapses == 1 && results[.good]!.lapses == 0)
            }
        }
    }

    @Test func intervalsAreSpreadByAFewPercentAndRepeatably() {
        for days in [1, 2] { #expect(Scheduler.spread(days, card: 5, review: 3) == days) }
        for (days, range) in [(3, 2...4), (10, 8...12), (30, 26...34), (365, 344...386)] {
            let results = Set((1...2000).map { Scheduler.spread(days, card: $0, review: 2) })
            #expect(results.min()! >= range.lowerBound && results.max()! <= range.upperBound, "\(days): \(results.sorted())")
            #expect(results.count > 1)
        }
        #expect(Scheduler.spread(100, card: 7, review: 4) == Scheduler.spread(100, card: 7, review: 4))
    }
}
