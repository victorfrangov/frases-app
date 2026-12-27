import Foundation

/// One answer you gave.
public struct Review: Identifiable, Hashable, Sendable {
    public let id: Int64
    public let date: Date
    public let rating: Rating
}

/// A day's answers added up.
public struct DayTotal: Hashable, Sendable {
    public let day: Int
    /// Every answer, including repeats of a card you're learning.
    public var answers = 0
    /// Cards you saw for the first time.
    public var new = 0
    /// Cards that had come back after a day or more, and how many of those you remembered.
    public var due = 0
    public var remembered = 0
    public var seconds = 0.0

    public init(day: Int) { self.day = day }
}

/// Everything you'd lose if it were deleted: progress, the log of answers, and settings.
final class ProgressStore {
    private let database: Database

    init(file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        database = try Database(file, readOnly: false)
        try database.execute("""
            PRAGMA journal_mode = WAL;
            CREATE TABLE IF NOT EXISTS progress (
                card_id INTEGER PRIMARY KEY,
                phase INTEGER NOT NULL,
                step INTEGER NOT NULL,
                stability REAL NOT NULL,
                difficulty REAL NOT NULL,
                due_time REAL,
                due_day INTEGER,
                last_reviewed REAL NOT NULL,
                reviews INTEGER NOT NULL,
                lapses INTEGER NOT NULL
            );
            CREATE TABLE IF NOT EXISTS review (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                card_id INTEGER NOT NULL,
                time REAL NOT NULL,
                day INTEGER NOT NULL,
                rating INTEGER NOT NULL,
                phase_before INTEGER NOT NULL, -- 0 when the card was new
                seconds REAL NOT NULL
            );
            CREATE INDEX IF NOT EXISTS review_day ON review (day);
            CREATE INDEX IF NOT EXISTS review_card ON review (card_id);
            CREATE TABLE IF NOT EXISTS suspended (card_id INTEGER PRIMARY KEY);
            CREATE TABLE IF NOT EXISTS setting (name TEXT PRIMARY KEY, value TEXT NOT NULL);
            """)
    }

    // MARK: Progress

    func loadProgress() throws -> [Int64: CardProgress] {
        let rows = try database.rows("""
            SELECT card_id, phase, step, stability, difficulty, due_time, due_day, last_reviewed, reviews, lapses FROM progress
            """) { row in
            (row.id(0), CardProgress(
                phase: Phase(rawValue: row.int(1)) ?? .review,
                step: row.int(2),
                memory: Memory(stability: row.real(3), difficulty: row.real(4)),
                due: row.isNull(5) ? .day(row.int(6)) : .time(Date(timeIntervalSince1970: row.real(5))),
                lastReviewed: Date(timeIntervalSince1970: row.real(7)),
                reviews: row.int(8),
                lapses: row.int(9)
            ))
        }
        return Dictionary(uniqueKeysWithValues: rows)
    }

    /// Saves an answer and its effect together. Returns the answer's id, for undoing it.
    func save(_ after: CardProgress, before: CardProgress?, card: Int64, rating: Rating, day: Int, seconds: Double) throws -> Int64 {
        try database.transaction {
            try write(after, card: card)
            try database.run(
                "INSERT INTO review (card_id, time, day, rating, phase_before, seconds) VALUES (?, ?, ?, ?, ?, ?)",
                .int(card), .real(after.lastReviewed.timeIntervalSince1970), .int(Int64(day)),
                .int(Int64(rating.rawValue)), .int(Int64(before?.phase.rawValue ?? 0)), .real(seconds)
            )
            return database.lastInsertedID
        }
    }

    func undo(review: Int64, card: Int64, restoring before: CardProgress?) throws {
        try database.transaction {
            try database.run("DELETE FROM review WHERE id = ?", .int(review))
            if let before {
                try write(before, card: card)
            } else {
                try database.run("DELETE FROM progress WHERE card_id = ?", .int(card))
            }
        }
    }

    private func write(_ progress: CardProgress, card: Int64) throws {
        let (time, day): (Database.Value, Database.Value) = switch progress.due {
        case .time(let date): (.real(date.timeIntervalSince1970), .null)
        case .day(let day): (.null, .int(Int64(day)))
        }
        try database.run(
            "INSERT OR REPLACE INTO progress VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            .int(card), .int(Int64(progress.phase.rawValue)), .int(Int64(progress.step)),
            .real(progress.memory.stability), .real(progress.memory.difficulty), time, day,
            .real(progress.lastReviewed.timeIntervalSince1970), .int(Int64(progress.reviews)), .int(Int64(progress.lapses))
        )
    }

    // MARK: Log

    func totals(since day: Int) throws -> [DayTotal] {
        try database.rows("""
            SELECT day, count(*), sum(phase_before = 0), sum(phase_before = 2), sum(phase_before = 2 AND rating > 1), sum(seconds)
            FROM review WHERE day >= ? GROUP BY day ORDER BY day
            """, .int(Int64(day))) { row in
            var total = DayTotal(day: row.int(0))
            (total.answers, total.new, total.due, total.remembered) = (row.int(1), row.int(2), row.int(3), row.int(4))
            total.seconds = row.real(5)
            return total
        }
    }

    func reviews(of card: Int64) throws -> [Review] {
        try database.rows("SELECT id, time, rating FROM review WHERE card_id = ? ORDER BY id DESC", .int(card)) {
            Review(id: $0.id(0), date: Date(timeIntervalSince1970: $0.real(1)), rating: Rating(rawValue: $0.int(2)) ?? .good)
        }
    }

    // MARK: Suspended cards

    func loadSuspended() throws -> Set<Int64> {
        Set(try database.rows("SELECT card_id FROM suspended") { $0.id(0) })
    }

    func setSuspended(_ suspended: Bool, card: Int64) throws {
        try database.run(suspended ? "INSERT OR IGNORE INTO suspended VALUES (?)" : "DELETE FROM suspended WHERE card_id = ?", .int(card))
    }

    // MARK: Settings

    func loadSettings() throws -> StudySettings {
        guard let json = try database.rows("SELECT value FROM setting WHERE name = 'study'", read: { $0.text(0) }).first else {
            return StudySettings()
        }
        return try JSONDecoder().decode(StudySettings.self, from: Data(json.utf8))
    }

    func save(_ settings: StudySettings) throws {
        let json = String(decoding: try JSONEncoder().encode(settings), as: UTF8.self)
        try database.run("INSERT OR REPLACE INTO setting VALUES ('study', ?)", .text(json))
    }
}
