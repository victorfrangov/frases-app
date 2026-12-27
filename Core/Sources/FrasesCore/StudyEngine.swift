import Foundation
import Observation

/// Decides what to show next and remembers every answer. The screens only display what it says.
@MainActor @Observable
public final class StudyEngine {
    /// Cards still to do today.
    public struct Remaining: Hashable, Sendable {
        public var new = 0, learning = 0, due = 0
        public var total: Int { new + learning + due }
    }

    public enum Status: Hashable, Sendable {
        case unseen, learning, known, suspended
    }

    public let deck: Deck
    public private(set) var progress: [Int64: CardProgress]
    public private(set) var suspended: Set<Int64>
    public private(set) var settings: StudySettings
    /// The card being studied, or nil when today's cards are done.
    public private(set) var current: Card?
    public private(set) var remaining = Remaining()
    public private(set) var today: DayTotal

    @ObservationIgnored private let store: ProgressStore
    @ObservationIgnored private let calendar: StudyCalendar
    @ObservationIgnored private let now: () -> Date
    private var undoable: [Action] = []
    private var lastAnswered: Int64?

    /// When nothing else is left, cards due within this long are shown early instead of making you wait.
    private static let learnAhead: TimeInterval = 20 * 60

    private enum Action {
        case answered(card: Int64, before: CardProgress?, review: Int64)
        case suspended(card: Int64)
    }

    public init(deck: Deck, progressFile: URL, calendar: StudyCalendar = StudyCalendar(), now: @escaping () -> Date = Date.init) throws {
        self.deck = deck
        self.calendar = calendar
        self.now = now
        store = try ProgressStore(file: progressFile)
        progress = try store.loadProgress()
        suspended = try store.loadSuspended()
        settings = try store.loadSettings()
        today = DayTotal(day: calendar.day(of: now()))
        try refresh()
    }

    // MARK: Studying

    /// Recounts today's cards. Call it whenever time may have passed, such as on returning to the app.
    public func refresh() throws {
        let day = calendar.day(of: now())
        today = try store.totals(since: day).first { $0.day == day } ?? DayTotal(day: day)
        remaining = Remaining(new: unseen(limit: newCardsLeft).count, learning: learningCards().count, due: dueCards().count)
    }

    /// Picks the next card.
    public func advance() throws {
        try refresh()
        current = nextCard()
    }

    /// What each button would do to a card if you pressed it now.
    public func outcomes(for card: Card) -> [Rating: CardProgress] {
        Scheduler(retention: settings.retention, calendar: calendar).outcomes(for: card.id, progress[card.id], now: now())
    }

    /// Records an answer to the current card and moves on to the next.
    public func answer(_ rating: Rating, seconds: TimeInterval) throws {
        guard let card = current, let after = outcomes(for: card)[rating] else { return }
        let before = progress[card.id]
        let review = try store.save(after, before: before, card: card.id, rating: rating, day: calendar.day(of: after.lastReviewed), seconds: seconds)
        progress[card.id] = after
        undoable.append(.answered(card: card.id, before: before, review: review))
        lastAnswered = card.id
        try advance()
    }

    public var canUndo: Bool { !undoable.isEmpty }

    /// Takes back the last answer or suspension and shows that card again.
    public func undo() throws {
        guard let action = undoable.last else { return }
        let id: Int64
        switch action {
        case .answered(let card, let before, let review):
            try store.undo(review: review, card: card, restoring: before)
            progress[card] = before
            id = card
        case .suspended(let card):
            try store.setSuspended(false, card: card)
            suspended.remove(card)
            id = card
        }
        undoable.removeLast()
        try refresh()
        current = deck[id]
    }

    /// Never shows the current card again, unless you undo it or bring it back from Browse.
    public func suspendCurrent() throws {
        guard let card = current else { return }
        try setSuspended(true, card)
        undoable.append(.suspended(card: card.id))
        try advance()
    }

    public func setSuspended(_ isSuspended: Bool, _ card: Card) throws {
        try store.setSuspended(isSuspended, card: card.id)
        if isSuspended { suspended.insert(card.id) } else { suspended.remove(card.id) }
        try refresh()
    }

    /// Adds new cards on top of today's number.
    public func learnMore(_ count: Int) throws {
        var changed = settings
        changed.extraNew = max(newCardsLeft, 0) + count + today.new - settings.newPerDay
        changed.extraNewDay = today.day
        try change(changed)
        try advance()
    }

    public func change(_ settings: StudySettings) throws {
        try store.save(settings)
        self.settings = settings
        try refresh()
    }

    // MARK: Choosing cards

    private func nextCard() -> Card? {
        let time = now()
        let learning = learningCards()
        if let ready = learning.first(where: { $0.due <= time }) { return deck[ready.card] }

        let due = dueCards()
        if let new = unseen(limit: 1).first, newCardsLeft > 0 {
            // Spread new cards evenly among the ones coming back.
            let newTotal = today.new + remaining.new
            let dueTotal = today.due + due.count
            if due.isEmpty || today.new * dueTotal <= today.due * newTotal { return new }
        }
        if let next = due.first { return deck[next] }

        // Only cards waiting out a few minutes are left. Avoid showing the same one twice running.
        let soon = learning.filter { $0.due <= time + Self.learnAhead }
        return (soon.first { $0.card != lastAnswered } ?? soon.first).flatMap { deck[$0.card] }
    }

    private var newCardsLeft: Int {
        let extra = settings.extraNewDay == today.day ? settings.extraNew : 0
        return max(settings.newPerDay + extra - today.new, 0)
    }

    private func unseen(limit: Int) -> [Card] {
        Array(deck.cards.lazy.filter { [settings, progress, suspended] card in
            card.difficulty >= settings.startingDifficulty && progress[card.id] == nil && !suspended.contains(card.id)
        }.prefix(limit))
    }

    private func learningCards() -> [(card: Int64, due: Date)] {
        progress.compactMap { id, card in
            if case .time(let due) = card.due, !suspended.contains(id) { (id, due) } else { nil }
        }.sorted { ($0.due, $0.card) < ($1.due, $1.card) }
    }

    /// Longest overdue first; cards due on the same day come in a different order each day.
    private func dueCards() -> [Int64] {
        progress.compactMap { id, card -> (Int64, Int)? in
            if case .day(let day) = card.due, day <= today.day, !suspended.contains(id) { (id, day) } else { nil }
        }
        .map { id, day in (id, day, Scheduler.scrambled(UInt64(bitPattern: id), UInt64(bitPattern: Int64(today.day)))) }
        .sorted { ($0.1, $0.2) < ($1.1, $1.2) }
        .map(\.0)
    }

    // MARK: Looking back and ahead

    public func status(of card: Card) -> Status {
        if suspended.contains(card.id) { return .suspended }
        guard let progress = progress[card.id] else { return .unseen }
        return progress.phase == .review ? .known : .learning
    }

    public func reviews(of card: Card) throws -> [Review] { try store.reviews(of: card.id) }

    /// One total per day, oldest first and ending today, including days without study.
    public func totals(lastDays count: Int) throws -> [DayTotal] {
        let first = today.day - count + 1
        let studied = Dictionary(uniqueKeysWithValues: try store.totals(since: first).map { ($0.day, $0) })
        return (first...today.day).map { studied[$0] ?? DayTotal(day: $0) }
    }

    /// Cards coming back on each day from today. Anything overdue counts as today.
    public func forecast(days count: Int) -> [Int] {
        var days = Array(repeating: 0, count: count)
        for (id, card) in progress where !suspended.contains(id) {
            switch card.due {
            case .time: days[0] += 1
            case .day(let day) where day < today.day + count: days[max(day - today.day, 0)] += 1
            case .day: break
            }
        }
        return days
    }

    /// The sentences you've seen, by how firmly you know them.
    public struct Stages: Hashable, Sendable {
        public var learning = 0
        public var known = 0
        /// Likely to be remembered three weeks from the last review.
        public var knownWell = 0
        public var seen: Int { learning + known + knownWell }
    }

    public var stages: Stages {
        progress.values.reduce(into: Stages()) { stages, card in
            if card.phase != .review {
                stages.learning += 1
            } else if card.memory.stability < 21 {
                stages.known += 1
            } else {
                stages.knownWell += 1
            }
        }
    }

    /// The next new sentence that current settings would introduce.
    public var nextUnseen: Card? { unseen(limit: 1).first }

    public func date(of day: Int) -> Date { calendar.date(of: day) }

    /// How long until a card comes back, such as "10 min" or "3 days".
    public func wait(until due: Due) -> String { Wait.text(due, now: now(), today: today.day) }
}
