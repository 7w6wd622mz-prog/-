import Foundation

struct BackupService {
    let db: SQLiteDatabase

    // MARK: 备份（SQLite 完整副本）

    func exportBackup() throws -> URL {
        let dir = try AppPaths.backupsDir()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = "yinyu-backup-\(formatter.string(from: Date())).sqlite"
        let url = dir.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        let escaped = url.path.replacingOccurrences(of: "'", with: "''")
        try db.exec("VACUUM INTO '\(escaped)';")
        return url
    }

    // MARK: 导出 JSON（可读格式）

    func exportJSON() throws -> URL {
        let dir = try AppPaths.backupsDir()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let url = dir.appendingPathComponent("yinyu-export-\(formatter.string(from: Date())).json")

        let works = try db.query("SELECT * FROM works WHERE deleted_at IS NULL ORDER BY created_at DESC")
        let snapshots = try db.query("SELECT * FROM work_metric_snapshots WHERE is_current = 1 ORDER BY captured_at DESC")
        let scripts = try db.query("SELECT * FROM scripts WHERE deleted_at IS NULL ORDER BY updated_at DESC")
        let knowledge = try db.query("SELECT * FROM knowledge_items ORDER BY confidence DESC")
        let predictions = try db.query("SELECT * FROM predictions ORDER BY created_at DESC")
        let growthReports = try db.query("SELECT * FROM growth_reports ORDER BY created_at DESC")
        let comparisons = try db.query("SELECT * FROM work_comparisons ORDER BY created_at DESC")
        let fanInsights = try db.query("SELECT * FROM app_settings WHERE key IN ('fan_analysis_json','fan_portrait_json','fan_interest_json')")
        let copyDrafts = try db.query("SELECT * FROM copy_drafts WHERE deleted_at IS NULL ORDER BY updated_at DESC")

        let payload: [String: Any] = [
            "exported_at": ISO8601DateFormatter().string(from: Date()),
            "works": works.map { $0.cols },
            "current_snapshots": snapshots.map { $0.cols },
            "scripts": scripts.map { $0.cols },
            "knowledge_items": knowledge.map { $0.cols },
            "predictions": predictions.map { $0.cols },
            "growth_reports": growthReports.map { $0.cols },
            "work_comparisons": comparisons.map { $0.cols },
            "fan_insights": fanInsights.map { $0.cols },
            "copy_drafts": copyDrafts.map { $0.cols }
        ]
        let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url, options: .atomic)
        return url
    }

    // MARK: 从备份恢复（覆盖业务表，保留登录账号）

    func importBackup(from backupURL: URL) throws {
        let path = backupURL.path.replacingOccurrences(of: "'", with: "''")
        try db.exec("PRAGMA foreign_keys = OFF;")
        try db.exec("ATTACH DATABASE '\(path)' AS bk;")

        let tables = [
            "works", "work_metric_snapshots", "screenshots", "screenshot_fields",
            "work_analyses", "account_checkups", "fan_persona_snapshots", "comments",
            "scripts", "script_versions", "knowledge_items", "knowledge_evidence",
            "inspiration_sessions", "inspiration_options", "predictions", "prediction_actuals",
            "growth_reports", "work_comparisons", "copy_drafts", "ai_requests"
        ]
        func backupHasTable(_ name: String) throws -> Bool {
            try db.query("SELECT name FROM bk.sqlite_master WHERE type = 'table' AND name = ?", [name]).first != nil
        }
        try db.exec("BEGIN IMMEDIATE;")
        do {
            for t in tables {
                try db.exec("DELETE FROM main.\(t);")
                // 兼容旧版本备份：旧备份里没有 growth_reports 等新表时跳过复制，避免恢复失败
                if try backupHasTable(t) {
                    try db.exec("INSERT INTO main.\(t) SELECT * FROM bk.\(t);")
                }
            }
            try db.exec("COMMIT;")
        } catch {
            try? db.exec("ROLLBACK;")
            try? db.exec("DETACH DATABASE bk;")
            try? db.exec("PRAGMA foreign_keys = ON;")
            throw error
        }
        try db.exec("DETACH DATABASE bk;")
        try db.exec("PRAGMA foreign_keys = ON;")
        db.notifyChanged()
    }

    // MARK: 清空业务数据（保留账号与设置）

    func clearBusinessData() throws {
        let tables = [
            "work_metric_snapshots", "works", "screenshot_fields", "screenshots",
            "work_analyses", "account_checkups", "fan_persona_snapshots", "comments",
            "script_versions", "scripts", "knowledge_evidence", "knowledge_items",
            "inspiration_options", "inspiration_sessions", "prediction_actuals", "predictions",
            "growth_reports", "work_comparisons", "copy_drafts", "ai_requests"
        ]
        try db.exec("BEGIN IMMEDIATE;")
        do {
            for t in tables {
                try db.exec("DELETE FROM \(t);")
            }
            try db.exec("DELETE FROM app_settings WHERE key IN ('account_followers','calib_high','calib_medium','calib_low','prediction_model_version','growth_goal_json','fan_analysis_json','fan_portrait_json','fan_interest_json');")
            try db.exec("COMMIT;")
        } catch {
            try? db.exec("ROLLBACK;")
            throw error
        }
        db.notifyChanged()
    }
}
