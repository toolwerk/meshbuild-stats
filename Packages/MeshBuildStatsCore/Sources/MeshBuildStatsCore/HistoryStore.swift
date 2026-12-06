import Foundation
import SQLite3

/// Verlauf in SQLite (SPEC §5): Tabelle `runs` je eigenem Auftrag, `slots` je Tag und
/// Rechner. Nicht thread-sicher; die App nutzt ihn nur vom Main Actor.
public final class HistoryStore {
    public struct Failure: Error, CustomStringConvertible {
        public var description: String
    }

    private var handle: OpaquePointer?
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    /// `path` nil: im Speicher (Tests, Demo).
    public init(path: String? = nil) throws {
        guard sqlite3_open(path ?? ":memory:", &handle) == SQLITE_OK else {
            throw Failure(description: "Verlauf nicht zu öffnen: \(path ?? ":memory:")")
        }
        try exec("""
            PRAGMA journal_mode = WAL;
            CREATE TABLE IF NOT EXISTS runs (
                id TEXT PRIMARY KEY, host TEXT, project TEXT NOT NULL, label TEXT NOT NULL,
                arrival REAL NOT NULL, started REAL, ended REAL, exit INTEGER, detached INTEGER NOT NULL DEFAULT 0
            );
            CREATE INDEX IF NOT EXISTS runs_when ON runs (coalesce(ended, started, arrival));
            CREATE TABLE IF NOT EXISTS slots (
                day TEXT NOT NULL, host TEXT NOT NULL, busy REAL NOT NULL, total REAL NOT NULL,
                PRIMARY KEY (day, host)
            );
            """)
    }

    deinit { sqlite3_close(handle) }

    // MARK: Schreiben

    /// Vorhandene Zeiten und Ergebnisse bleiben; neue füllen nur Lücken. So schadet es nicht,
    /// wenn nach einem Neustart der App fertige Aufträge erneut gemeldet werden.
    public func save(_ update: JobTracker.Update) throws {
        guard !update.runs.isEmpty || !update.samples.isEmpty else { return }
        try exec("BEGIN")
        do {
            for run in update.runs {
                let host: Value = run.host.map { .text($0) } ?? .null
                let started: Value = run.started.map { .double($0.timeIntervalSince1970) } ?? .null
                let ended: Value = run.ended.map { .double($0.timeIntervalSince1970) } ?? .null
                let exit: Value = run.exit.map { .int($0) } ?? .null
                let bindings: [Value] = [.text(run.id), host, .text(run.project), .text(run.label),
                                         .double(run.arrival.timeIntervalSince1970), started, ended, exit,
                                         .int(run.detached ? 1 : 0)]
                try run_("""
                    INSERT INTO runs (id, host, project, label, arrival, started, ended, exit, detached)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET
                        started = coalesce(runs.started, excluded.started),
                        ended = coalesce(runs.ended, excluded.ended),
                        exit = coalesce(runs.exit, excluded.exit),
                        detached = max(runs.detached, excluded.detached)
                    """, bindings)
            }
            for sample in update.samples {
                try run_("""
                    INSERT INTO slots (day, host, busy, total) VALUES (?, ?, ?, ?)
                    ON CONFLICT(day, host) DO UPDATE SET busy = slots.busy + excluded.busy, total = slots.total + excluded.total
                    """, [.text(sample.day), .text(sample.host), .double(sample.busySeconds), .double(sample.totalSeconds)])
            }
            try exec("COMMIT")
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
    }

    // MARK: Lesen

    /// Dauern der jüngsten grünen Läufe eines Auftrags, für die Takt-Marke.
    public func recentDurations(project: String, label: String, limit: Int = Takt.window) throws -> [TimeInterval] {
        try run_("""
            SELECT ended - started FROM runs
            WHERE project = ? AND label = ? AND exit = 0 AND started IS NOT NULL AND ended IS NOT NULL
            ORDER BY ended DESC LIMIT ?
            """, [.text(project), .text(label), .int(limit)]).map { $0[0].double }
    }

    public func runs(since: Date) throws -> [RunRecord] {
        try run_("""
            SELECT id, host, project, label, arrival, started, ended, exit, detached FROM runs
            WHERE coalesce(ended, started, arrival) >= ? ORDER BY coalesce(ended, started, arrival)
            """, [.double(since.timeIntervalSince1970)]).map { row in
            RunRecord(id: row[0].text ?? "", host: row[1].text, project: row[2].text ?? "",
                      label: row[3].text ?? "", arrival: Date(timeIntervalSince1970: row[4].double),
                      started: row[5].date, ended: row[6].date, exit: row[7].optionalInt,
                      detached: row[8].int != 0)
        }
    }

    public func slots(sinceDay: String) throws -> [SlotSample] {
        try run_("SELECT day, host, busy, total FROM slots WHERE day >= ? ORDER BY day, host", [.text(sinceDay)]).map {
            SlotSample(day: $0[0].text ?? "", host: $0[1].text ?? "", busySeconds: $0[2].double, totalSeconds: $0[3].double)
        }
    }

    /// Ältester Eintrag, für „aufgezeichnet seit“.
    public func firstRecord() throws -> Date? {
        try run_("SELECT min(coalesce(started, arrival)) FROM runs").first?.first?.date
    }

    // MARK: SQLite

    enum Value {
        case int(Int), double(Double), text(String), null

        var int: Int { if case .int(let v) = self { v } else if case .double(let v) = self { Int(v) } else { 0 } }
        var optionalInt: Int? { if case .int(let v) = self { v } else { nil } }
        var double: Double { if case .double(let v) = self { v } else if case .int(let v) = self { Double(v) } else { 0 } }
        var text: String? { if case .text(let v) = self { v } else { nil } }
        var date: Date? {
            switch self {
            case .double(let v): Date(timeIntervalSince1970: v)
            case .int(let v): Date(timeIntervalSince1970: TimeInterval(v))
            default: nil
            }
        }
    }

    private func exec(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw error() }
    }

    @discardableResult
    private func run_(_ sql: String, _ bindings: [Value] = []) throws -> [[Value]] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else { throw error() }
        defer { sqlite3_finalize(statement) }
        for (index, value) in bindings.enumerated() {
            let position = Int32(index + 1)
            switch value {
            case .int(let v): sqlite3_bind_int64(statement, position, Int64(v))
            case .double(let v): sqlite3_bind_double(statement, position, v)
            case .text(let v): sqlite3_bind_text(statement, position, v, -1, Self.transient)
            case .null: sqlite3_bind_null(statement, position)
            }
        }
        var rows: [[Value]] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                rows.append((0..<sqlite3_column_count(statement)).map { column(statement, $0) })
            case SQLITE_DONE:
                return rows
            default:
                throw error()
            }
        }
    }

    private func column(_ statement: OpaquePointer, _ index: Int32) -> Value {
        switch sqlite3_column_type(statement, index) {
        case SQLITE_INTEGER: .int(Int(sqlite3_column_int64(statement, index)))
        case SQLITE_FLOAT: .double(sqlite3_column_double(statement, index))
        case SQLITE_TEXT: .text(String(cString: sqlite3_column_text(statement, index)))
        default: .null
        }
    }

    private func error() -> Failure {
        Failure(description: "Verlauf: \(String(cString: sqlite3_errmsg(handle)))")
    }
}
