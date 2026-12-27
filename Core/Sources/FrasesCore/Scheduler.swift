import Foundation

public enum Phase: Int, Sendable {
    /// New to you: comes back within minutes.
    case learning = 1
    /// Known: comes back after days, then months.
    case review = 2
    /// Forgotten during a review: comes back within minutes again.
    case relearning = 3
}

public enum Due: Hashable, Sendable {
    case time(Date)
    case day(Int)
}

/// Where you are with one card. A card you have never answered has none.
public struct CardProgress: Hashable, Sendable {
    public var phase: Phase
    /// Which of the short waits a learning card is on.
    public var step: Int
    public var memory: Memory
    public var due: Due
    public var lastReviewed: Date
    public var reviews: Int
    /// Times you forgot it after knowing it.
    public var lapses: Int
}

/// Works out what each answer button does. The waits are Anki's defaults.
struct Scheduler: Sendable {
    private static let learningSteps: [TimeInterval] = [60, 600]
    private static let relearningSteps: [TimeInterval] = [600]

    let fsrs: FSRS
    let calendar: StudyCalendar
    /// Off only when comparing against the reference scheduler.
    var spreadsIntervals = true

    init(retention: Double, calendar: StudyCalendar) {
        fsrs = FSRS(retention: retention)
        self.calendar = calendar
    }

    /// The result of every button at once, so the wait shown on a button is the one you get.
    func outcomes(for card: Int64, _ before: CardProgress?, now: Date) -> [Rating: CardProgress] {
        let today = calendar.day(of: now)
        var results: [Rating: CardProgress] = [:]
        var days: [Rating: Int] = [:]

        for rating in Rating.allCases {
            let memory = before.map {
                fsrs.next($0.memory, rating, daysSinceReview: today - calendar.day(of: $0.lastReviewed))
            } ?? fsrs.firstMemory(rating)
            var after = CardProgress(
                phase: .review, step: 0, memory: memory, due: .day(today), lastReviewed: now,
                reviews: (before?.reviews ?? 0) + 1,
                lapses: (before?.lapses ?? 0) + (before?.phase == .review && rating == .again ? 1 : 0)
            )
            if let (step, wait) = shortWait(before, rating) {
                let known = before?.phase == .review || before?.phase == .relearning
                after.phase = known ? .relearning : .learning
                after.step = step
                after.due = .time(now + wait)
            } else {
                let interval = fsrs.interval(memory)
                days[rating] = spreadsIntervals ? Self.spread(interval, card: card, review: after.reviews) : interval
            }
            results[rating] = after
        }

        // A better answer always waits at least a day longer.
        if spreadsIntervals {
            if let hard = days[.hard], let good = days[.good] {
                days[.hard] = min(hard, good)
                days[.good] = max(good, min(hard, good) + 1)
            }
            if let good = days[.good], let easy = days[.easy] { days[.easy] = max(easy, good + 1) }
        }
        for (rating, wait) in days { results[rating]!.due = .day(today + wait) }
        return results
    }

    /// The step and wait for an answer that brings the card back within minutes, or nil if it moves on to days.
    private func shortWait(_ before: CardProgress?, _ rating: Rating) -> (step: Int, wait: TimeInterval)? {
        if before?.phase == .review { return rating == .again ? (0, Self.relearningSteps[0]) : nil }
        let steps = before?.phase == .relearning ? Self.relearningSteps : Self.learningSteps
        let step = before?.step ?? 0
        switch rating {
        case .again: return (0, steps[0])
        case .hard where step > 0: return (step, steps[step])
        case .hard: return (0, steps.count > 1 ? (steps[0] + steps[1]) / 2 : steps[0] * 1.5)
        case .good: return step + 1 < steps.count ? (step + 1, steps[step + 1]) : nil
        case .easy: return nil
        }
    }

    /// Moves an interval by a few percent so that cards learned together don't all return on one day.
    /// The same card and review always get the same amount.
    static func spread(_ days: Int, card: Int64, review: Int) -> Int {
        guard days >= 3 else { return days }
        let d = Double(days)
        let reach = 1 + 0.15 * (min(d, 7) - 2.5) + 0.1 * max(min(d, 20) - 7, 0) + 0.05 * max(d - 20, 0)
        let earliest = max(2, Int((d - reach).rounded()))
        let latest = min(Int((d + reach).rounded()), FSRS.longestInterval)
        return earliest + Int(scrambled(UInt64(bitPattern: card), UInt64(review)) % UInt64(latest - earliest + 1))
    }

    /// A repeatable stand-in for randomness (SplitMix64).
    static func scrambled(_ a: UInt64, _ b: UInt64) -> UInt64 {
        var z = a &+ (b &+ 1) &* 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
