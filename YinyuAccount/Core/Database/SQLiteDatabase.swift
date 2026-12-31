import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

enum DBError: LocalizedError {
    case open(String)
    case prepare(String)
    case step(String)

    var errorDescription: String? {
        switch self {
        case .open(let m): return "数据库打开失败：\(m)"
        case .prepare(let m): return "SQL 准备失败：\(m)"
        case .step(let m): return "SQL 执行失败：\(m)"
        }
    }
}

struct DBRow {
    let cols: [String: Any]

    func string(_ key: String) -> String? {
        if let s = cols[key] as? String { return s }
        if let n = cols[key] as? NSNumber { return n.stringValue }
        return nil
    }

    func int(_ key: String) -> Int? {
        if let n = cols[key] as? NSNumber { return n.intValue }
        if let s = cols[key] as? String { return Int(s) }
        return nil
    }

    func double(_ key: String) -> Double? {
        if let n = cols[key] as? NSNumber { return n.doubleValue }
        if let s = cols[key] as? String { return Double(s) }
        return nil
    }

    func bool(_ key: String) -> Bool {
        (int(key) ?? 0) != 0
    }

    func date(_ key: String) -> Date? {
        guard let v = double(key) else { return nil }
        return Date(timeIntervalSince1970: v)
    }

    func stringArray(_ key: String) -> [String] {
        guard let s = string(key), let data = s.data(using: .utf8),
              let arr = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return arr
    }
}

final class SQLiteDatabase {
    private var handle: OpaquePointer?
    var versionObserver: (() -> Void)?

    init(path: String) throws {
        if sqlite3_open_v2(path, &handle, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) != SQLITE_OK {
            let msg = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            throw DBError.open(msg)
        }
        try exec("PRAGMA journal_mode=WAL;")
        try exec("PRAGMA foreign_keys=ON;")
    }

    deinit {
        if let handle = handle { sqlite3_close(handle) }
    }

    private func bind(_ stmt: OpaquePointer?, _ params: [Any?]) {
        for (i, p) in params.enumerated() {
            let idx = Int32(i + 1)
            if p == nil {
                sqlite3_bind_null(stmt, idx)
            } else if let v = p as? String {
                sqlite3_bind_text(stmt, idx, v, -1, SQLITE_TRANSIENT)
            } else if let v = p as? Int {
                sqlite3_bind_int64(stmt, idx, Int64(v))
            } else if let v = p as? Int64 {
                sqlite3_bind_int64(stmt, idx, v)
            } else if let v = p as? Double {
                sqlite3_bind_double(stmt, idx, v)
            } else if let v = p as? Bool {
                sqlite3_bind_int(stmt, idx, v ? 1 : 0)
            } else if let v = p as? Date {
                sqlite3_bind_double(stmt, idx, v.timeIntervalSince1970)
            } else {
                sqlite3_bind_text(stmt, idx, "\(p!)", -1, SQLITE_TRANSIENT)
            }
        }
    }

    func exec(_ sql: String) throws {
        var err: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(handle, sql, nil, nil, &err) != SQLITE_OK {
            let msg = err.map { String(cString: $0) } ?? "unknown"
            sqlite3_free(err)
            throw DBError.step(msg)
        }
    }

    @discardableResult
    func run(_ sql: String, _ params: [Any?] = []) throws -> Int {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw DBError.prepare(String(cString: sqlite3_errmsg(handle)))
        }
        defer { sqlite3_finalize(stmt) }
        bind(stmt, params)
        let rc = sqlite3_step(stmt)
        guard rc == SQLITE_DONE || rc == SQLITE_ROW else {
            throw DBError.step(String(cString: sqlite3_errmsg(handle)))
        }
        return Int(sqlite3_changes(handle))
    }

    func query(_ sql: String, _ params: [Any?] = []) throws -> [DBRow] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw DBError.prepare(String(cString: sqlite3_errmsg(handle)))
        }
        defer { sqlite3_finalize(stmt) }
        bind(stmt, params)
        var rows: [DBRow] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            var cols: [String: Any] = [:]
            let count = sqlite3_column_count(stmt)
            for i in 0..<count {
                let name = String(cString: sqlite3_column_name(stmt, i))
                let type = sqlite3_column_type(stmt, i)
                switch type {
                case SQLITE_INTEGER:
                    cols[name] = NSNumber(value: sqlite3_column_int64(stmt, i))
                case SQLITE_FLOAT:
                    cols[name] = NSNumber(value: sqlite3_column_double(stmt, i))
                case SQLITE_TEXT:
                    if let c = sqlite3_column_text(stmt, i) {
                        cols[name] = String(cString: c)
                    }
                default:
                    break
                }
            }
            rows.append(DBRow(cols: cols))
        }
        return rows
    }

    func scalarInt(_ sql: String, _ params: [Any?] = []) throws -> Int {
        guard let first = try query(sql, params).first else { return 0 }
        if let n = first.cols.values.first as? NSNumber { return n.intValue }
        return 0
    }

    var userVersion: Int {
        get { (try? scalarInt("PRAGMA user_version;")) ?? 0 }
        set { try? exec("PRAGMA user_version = \(newValue);") }
    }

    func notifyChanged() {
        versionObserver?()
    }
}
