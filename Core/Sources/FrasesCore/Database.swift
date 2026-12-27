import Foundation
import SQLite3

public struct DatabaseError: Error, CustomStringConvertible {
    /// Fit to show to a person, so it leaves out the SQL.
    public let description: String
    public var sql: String?
}

/// The small part of SQLite this app needs.
final class Database {
    enum Value {
        case int(Int64), real(Double), text(String), null
    }

    struct Row {
        fileprivate let statement: OpaquePointer

        func int(_ column: Int32) -> Int { Int(sqlite3_column_int64(statement, column)) }
        func id(_ column: Int32) -> Int64 { sqlite3_column_int64(statement, column) }
        func real(_ column: Int32) -> Double { sqlite3_column_double(statement, column) }
        func text(_ column: Int32) -> String { String(cString: sqlite3_column_text(statement, column)) }
        func isNull(_ column: Int32) -> Bool { sqlite3_column_type(statement, column) == SQLITE_NULL }
        func data(_ column: Int32) -> Data {
            guard let bytes = sqlite3_column_blob(statement, column) else { return Data() }
            return Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, column)))
        }
    }

    private let handle: OpaquePointer

    init(_ file: URL, readOnly: Bool) throws {
        // The app bundle can't be written to on a real phone, so promise SQLite the file never changes.
        // Otherwise it would try to create lock files next to it.
        let name = readOnly ? file.absoluteString + "?immutable=1" : file.path(percentEncoded: false)
        let flags = readOnly ? SQLITE_OPEN_READONLY | SQLITE_OPEN_URI : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE
        var opened: OpaquePointer?
        let code = sqlite3_open_v2(name, &opened, flags, nil)
        guard code == SQLITE_OK, let opened else {
            sqlite3_close(opened)
            throw DatabaseError(description: "Can't open \(file.lastPathComponent): \(String(cString: sqlite3_errstr(code)))")
        }
        handle = opened
        // Wait briefly if something else is using the file, such as a backup.
        sqlite3_busy_timeout(handle, 1000)
    }

    deinit { sqlite3_close(handle) }

    var lastInsertedID: Int64 { sqlite3_last_insert_rowid(handle) }

    func execute(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw failure(sql) }
    }

    func run(_ sql: String, _ values: Value...) throws {
        _ = try query(sql, values) { _ in }
    }

    func rows<T>(_ sql: String, _ values: Value..., read: (Row) throws -> T) throws -> [T] {
        try query(sql, values, read)
    }

    /// Either everything in `body` is saved or none of it is.
    func transaction<T>(_ body: () throws -> T) throws -> T {
        try execute("BEGIN IMMEDIATE")
        do {
            let result = try body()
            try execute("COMMIT")
            return result
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    private func query<T>(_ sql: String, _ values: [Value], _ read: (Row) throws -> T) throws -> [T] {
        var prepared: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &prepared, nil) == SQLITE_OK, let statement = prepared else {
            throw failure(sql)
        }
        defer { sqlite3_finalize(statement) }

        let copied = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (index, value) in zip(Int32(1)..., values) {
            switch value {
            case .int(let int): sqlite3_bind_int64(statement, index, int)
            case .real(let double): sqlite3_bind_double(statement, index, double)
            case .text(let string): sqlite3_bind_text(statement, index, string, -1, copied)
            case .null: sqlite3_bind_null(statement, index)
            }
        }

        var results: [T] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: results.append(try read(Row(statement: statement)))
            case SQLITE_DONE: return results
            default: throw failure(sql)
            }
        }
    }

    private func failure(_ sql: String) -> DatabaseError {
        let message = String(cString: sqlite3_errmsg(handle))
        return DatabaseError(description: message.prefix(1).uppercased() + message.dropFirst() + ".", sql: sql)
    }
}
