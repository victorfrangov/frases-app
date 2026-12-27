import Foundation

public enum Rating: Int, CaseIterable, Sendable {
    case again = 1, hard, good, easy
}

/// How well one card is remembered, as FSRS models it.
public struct Memory: Hashable, Sendable {
    /// Days until the chance of recalling the card drops to 90%.
    public var stability: Double
    /// From 1 (easy) to 10 (hard).
    public var difficulty: Double
}

/// FSRS-6, the scheduling algorithm Anki offers, with its default weights.
///
/// Ported from py-fsrs 6.3.4 (MIT), the reference implementation. `FSRSTests` replays
/// thousands of reviews recorded from it and expects identical numbers.
struct FSRS: Sendable {
    private static let w = [
        0.212, 1.2931, 2.3065, 8.2956, 6.4133, 0.8334, 3.0194, 0.001, 1.8722, 0.1666, 0.796,
        1.4835, 0.0614, 0.2629, 1.6483, 0.6014, 1.8729, 0.5425, 0.0912, 0.0658, 0.1542,
    ]
    private static let decay = -w[20]
    private static let factor = pow(0.9, 1 / decay) - 1
    static let longestInterval = 36_500

    /// The chance of recall a card should still have when it comes back, such as 0.9.
    let retention: Double

    func firstMemory(_ rating: Rating) -> Memory {
        Memory(stability: Self.w[rating.rawValue - 1], difficulty: Self.clamped(Self.firstDifficulty(rating)))
    }

    func next(_ memory: Memory, _ rating: Rating, daysSinceReview days: Int) -> Memory {
        let stability = days < 1
            ? Self.stabilityAfterSameDayReview(memory, rating)
            : Self.stability(after: rating, memory, recall: Self.recallChance(memory, daysSinceReview: days))
        return Memory(stability: max(stability, 0.001), difficulty: Self.difficulty(after: rating, memory))
    }

    /// Whole days to wait until the chance of recall falls to `retention`.
    func interval(_ memory: Memory) -> Int {
        let days = memory.stability / Self.factor * (pow(retention, 1 / Self.decay) - 1)
        return Int(min(max(days.rounded(.toNearestOrEven), 1), Double(Self.longestInterval)))
    }

    static func recallChance(_ memory: Memory, daysSinceReview days: Int) -> Double {
        pow(1 + factor * Double(days) / memory.stability, decay)
    }

    // MARK: Formulas

    private static func clamped(_ difficulty: Double) -> Double { min(max(difficulty, 1), 10) }

    private static func firstDifficulty(_ rating: Rating) -> Double {
        w[4] - exp(w[5] * Double(rating.rawValue - 1)) + 1
    }

    private static func difficulty(after rating: Rating, _ memory: Memory) -> Double {
        let change = -w[6] * Double(rating.rawValue - 3)
        let damped = memory.difficulty + (10 - memory.difficulty) * change / 9
        return clamped(w[7] * firstDifficulty(.easy) + (1 - w[7]) * damped)
    }

    private static func stabilityAfterSameDayReview(_ memory: Memory, _ rating: Rating) -> Double {
        let growth = exp(w[17] * (Double(rating.rawValue - 3) + w[18])) * pow(memory.stability, -w[19])
        return memory.stability * (rating == .again ? growth : max(growth, 1))
    }

    private static func stability(after rating: Rating, _ memory: Memory, recall: Double) -> Double {
        let (s, d) = (memory.stability, memory.difficulty)
        if rating == .again {
            let forgotten = w[11] * pow(d, -w[12]) * (pow(s + 1, w[13]) - 1) * exp((1 - recall) * w[14])
            return min(forgotten, s / exp(w[17] * w[18]))
        }
        let adjustment = rating == .hard ? w[15] : rating == .easy ? w[16] : 1
        return s * (1 + exp(w[8]) * (11 - d) * pow(s, -w[9]) * (exp((1 - recall) * w[10]) - 1) * adjustment)
    }
}
