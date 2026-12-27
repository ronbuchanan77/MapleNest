import Foundation
import MapleNestEngine
import SQLite3

/// The Household's plan in one local SQLite file (ADR 0001). The file holds the plan as one
/// document in the documented JSON format, so the file and the JSON export never drift apart.
/// Files from version 1.0 can also have a `scenarios` table, which is left as it is.
public struct PlanFile: Sendable {
    public let url: URL

    /// Opens the file at `url`, creating it and its folder if needed.
    public init(url: URL) throws {
        self.url = url
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try withDatabase { db in
            try db.execute("""
                CREATE TABLE IF NOT EXISTS plan (
                    id INTEGER PRIMARY KEY CHECK (id = 1),
                    json TEXT NOT NULL,
                    saved_at TEXT NOT NULL
                )
                """)
        }
    }

    /// The saved plan, or nil if nothing has been saved to this file yet.
    public func load() throws -> Plan? {
        try withDatabase { db in
            guard let json = try db.queryText("SELECT json FROM plan WHERE id = 1") else { return nil }
            return try PlanJSON.decode(Data(json.utf8))
        }
    }

    /// Replaces the saved plan.
    public func save(_ plan: Plan) throws {
        let json = String(decoding: try PlanJSON.encode(plan), as: UTF8.self)
        try withDatabase { db in
            try db.execute(
                "INSERT OR REPLACE INTO plan (id, json, saved_at) VALUES (1, ?, ?)",
                json, ISO8601DateFormatter().string(from: Date())
            )
        }
    }

    /// Writes a consistent copy of the whole file to `destination`, which must not exist yet.
    public func writeCopy(to destination: URL) throws {
        try withDatabase { db in try db.execute("VACUUM INTO ?", destination.path) }
    }

    private func withDatabase<T>(_ body: (Database) throws -> T) throws -> T {
        let db = try Database(path: url.path)
        defer { db.close() }
        return try body(db)
    }
}

public struct PlanFileError: Error, CustomStringConvertible {
    public let description: String
}

/// A thin wrapper over the SQLite C API: just what PlanFile needs.
private final class Database {
    private var handle: OpaquePointer?
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(path: String) throws {
        guard sqlite3_open_v2(path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            sqlite3_close(handle)
            throw PlanFileError(description: "Could not open the plan file at \(path): \(message)")
        }
    }

    func close() { sqlite3_close(handle) }

    func execute(_ sql: String, _ parameters: String...) throws {
        let statement = try prepare(sql, parameters)
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_DONE else { throw error() }
    }

    func queryText(_ sql: String) throws -> String? {
        let statement = try prepare(sql, [])
        defer { sqlite3_finalize(statement) }
        switch sqlite3_step(statement) {
        case SQLITE_ROW: return sqlite3_column_text(statement, 0).map { String(cString: $0) }
        case SQLITE_DONE: return nil
        default: throw error()
        }
    }

    private func prepare(_ sql: String, _ parameters: [String]) throws -> OpaquePointer? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { throw error() }
        for (i, value) in parameters.enumerated() {
            sqlite3_bind_text(statement, Int32(i + 1), value, -1, Database.transient)
        }
        return statement
    }

    private func error() -> PlanFileError {
        PlanFileError(description: String(cString: sqlite3_errmsg(handle)))
    }
}
