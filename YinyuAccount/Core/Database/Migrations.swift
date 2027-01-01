import Foundation

enum Migrations {
    static let currentVersion = 4

    static func migrate(_ db: SQLiteDatabase) throws {
        if db.userVersion < 1 {
            try db.exec(SchemaV1.sql)
            db.userVersion = 1
        }
        if db.userVersion < 2 {
            try db.exec(SchemaV2.sql)
            db.userVersion = 2
        }
        if db.userVersion < 3 {
            try db.exec(SchemaV3.sql)
            db.userVersion = 3
        }
        if db.userVersion < 4 {
            try db.exec(SchemaV4.sql)
            db.userVersion = 4
        }
    }
}

/// v4：只新增 AI 参考文案库表，不改动任何已有表与数据（更新保留历史记录）
enum SchemaV4 {
    static let sql = """
    CREATE TABLE IF NOT EXISTS copy_drafts (
      id            TEXT PRIMARY KEY,
      title         TEXT NOT NULL,
      body          TEXT NOT NULL,
      topics_json   TEXT DEFAULT '[]',
      direction     TEXT,
      rationale     TEXT,
      scene         TEXT,
      emotion       TEXT,
      duration_sec  INTEGER,
      status        TEXT NOT NULL DEFAULT 'draft',
      source        TEXT NOT NULL DEFAULT 'ai',
      is_favorite   INTEGER NOT NULL DEFAULT 0,
      batch_id      TEXT,
      created_at    INTEGER NOT NULL,
      updated_at    INTEGER NOT NULL,
      deleted_at    INTEGER
    );
    CREATE INDEX IF NOT EXISTS idx_copy_drafts_time ON copy_drafts(updated_at DESC);
    """
}

/// v3：只新增高/低质量作品对比报告表，不改动任何已有表与数据（更新保留历史记录）
enum SchemaV3 {
    static let sql = """
    CREATE TABLE IF NOT EXISTS work_comparisons (
      id            TEXT PRIMARY KEY,
      created_at    INTEGER NOT NULL,
      period_days   INTEGER NOT NULL,
      pool_size     INTEGER NOT NULL,
      high_work_id  TEXT NOT NULL,
      low_work_id   TEXT NOT NULL,
      local_json    TEXT NOT NULL,
      ai_json       TEXT,
      confidence    REAL NOT NULL,
      sample_size   INTEGER NOT NULL,
      model_version TEXT,
      ai_used       INTEGER DEFAULT 0
    );
    CREATE INDEX IF NOT EXISTS idx_comparison_time ON work_comparisons(created_at DESC);
    """
}

/// v2：只新增增长报告表，不改动任何已有表与数据（更新保留历史记录）
enum SchemaV2 {
    static let sql = """
    CREATE TABLE IF NOT EXISTS growth_reports (
      id            TEXT PRIMARY KEY,
      created_at    INTEGER NOT NULL,
      period_days   INTEGER,
      local_json    TEXT NOT NULL,
      ai_json       TEXT,
      confidence    REAL NOT NULL,
      sample_size   INTEGER NOT NULL,
      model_version TEXT,
      ai_used       INTEGER DEFAULT 0
    );
    CREATE INDEX IF NOT EXISTS idx_growth_time ON growth_reports(created_at DESC);
    """
}

enum SchemaV1 {
    static let sql = """
    CREATE TABLE IF NOT EXISTS app_user (
      id            INTEGER PRIMARY KEY CHECK (id = 1),
      username      TEXT NOT NULL,
      password_hash TEXT NOT NULL,
      password_salt TEXT NOT NULL,
      created_at    INTEGER NOT NULL
    );

    CREATE TABLE IF NOT EXISTS works (
      id               TEXT PRIMARY KEY,
      platform_work_id TEXT,
      title            TEXT NOT NULL,
      dedupe_key       TEXT NOT NULL UNIQUE,
      publish_time     INTEGER,
      duration_sec     INTEGER,
      topics_json      TEXT DEFAULT '[]',
      scene            TEXT,
      emotion          TEXT,
      opening_style    TEXT,
      cover_text       TEXT,
      script_id        TEXT,
      source           TEXT NOT NULL,
      created_at       INTEGER NOT NULL,
      updated_at       INTEGER NOT NULL,
      deleted_at       INTEGER
    );
    CREATE INDEX IF NOT EXISTS idx_works_publish ON works(publish_time);
    CREATE INDEX IF NOT EXISTS idx_works_scene   ON works(scene);

    CREATE TABLE IF NOT EXISTS work_metric_snapshots (
      id               TEXT PRIMARY KEY,
      work_id          TEXT NOT NULL REFERENCES works(id) ON DELETE CASCADE,
      captured_at      INTEGER NOT NULL,
      plays            INTEGER,
      likes            INTEGER,
      comments         INTEGER,
      shares           INTEGER,
      collects         INTEGER,
      followers_gained INTEGER,
      followers_lost   INTEGER,
      completion_rate  REAL,
      avg_watch_sec    REAL,
      source           TEXT NOT NULL,
      screenshot_id    TEXT,
      field_confidence REAL DEFAULT 1.0,
      is_current       INTEGER DEFAULT 1,
      created_at       INTEGER NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_snap_work_time ON work_metric_snapshots(work_id, captured_at DESC);
    CREATE UNIQUE INDEX IF NOT EXISTS uq_snap_work_shot ON work_metric_snapshots(work_id, screenshot_id)
      WHERE screenshot_id IS NOT NULL;

    CREATE TABLE IF NOT EXISTS screenshots (
      id            TEXT PRIMARY KEY,
      file_name     TEXT,
      local_path    TEXT NOT NULL,
      file_sha256   TEXT NOT NULL UNIQUE,
      screen_type   TEXT,
      imported_at   INTEGER NOT NULL,
      ocr_status    TEXT NOT NULL DEFAULT 'pending',
      ocr_text      TEXT,
      parsed_json   TEXT,
      parser_engine TEXT,
      parser_ver    TEXT,
      linked_work_id TEXT,
      review_status TEXT NOT NULL DEFAULT 'draft'
    );
    CREATE INDEX IF NOT EXISTS idx_shot_type ON screenshots(screen_type, review_status);

    CREATE TABLE IF NOT EXISTS screenshot_fields (
      id              TEXT PRIMARY KEY,
      screenshot_id   TEXT NOT NULL REFERENCES screenshots(id) ON DELETE CASCADE,
      field_key       TEXT NOT NULL,
      raw_value       TEXT,
      parsed_value    TEXT,
      normalized_num  REAL,
      confidence      REAL NOT NULL DEFAULT 0,
      ambiguity       INTEGER NOT NULL DEFAULT 0,
      issue_note      TEXT,
      confirmed_value TEXT,
      is_confirmed    INTEGER NOT NULL DEFAULT 0,
      bbox_json       TEXT
    );
    CREATE INDEX IF NOT EXISTS idx_shot_fields ON screenshot_fields(screenshot_id);

    CREATE TABLE IF NOT EXISTS work_analyses (
      id            TEXT PRIMARY KEY,
      work_id       TEXT NOT NULL REFERENCES works(id) ON DELETE CASCADE,
      analyzed_at   INTEGER NOT NULL,
      overall_score REAL,
      opening_score REAL,
      emotion_score REAL,
      interaction_score REAL,
      follow_score  REAL,
      scores_json   TEXT,
      comparison_json TEXT,
      sample_size   INTEGER NOT NULL,
      confidence    REAL NOT NULL,
      model_version TEXT,
      ai_request_id TEXT
    );
    CREATE INDEX IF NOT EXISTS idx_wanalysis_work ON work_analyses(work_id, analyzed_at DESC);

    CREATE TABLE IF NOT EXISTS account_checkups (
      id            TEXT PRIMARY KEY,
      created_at    INTEGER NOT NULL,
      period_days   INTEGER,
      overall_score REAL,
      dimensions_json TEXT NOT NULL,
      strengths_json TEXT,
      issues_json    TEXT,
      risks_json     TEXT,
      suggestions_json TEXT,
      sample_size   INTEGER NOT NULL,
      data_coverage_json TEXT,
      confidence    REAL NOT NULL,
      model_version TEXT,
      ai_request_id TEXT
    );

    CREATE TABLE IF NOT EXISTS fan_persona_snapshots (
      id            TEXT PRIMARY KEY,
      captured_at   INTEGER NOT NULL,
      source        TEXT NOT NULL,
      screenshot_id TEXT,
      sample_size   INTEGER NOT NULL,
      interests_json TEXT,
      voice_pref_json TEXT,
      emotion_pref_json TEXT,
      title_style_json TEXT,
      keywords_json TEXT,
      habits_json   TEXT,
      confidence    REAL NOT NULL,
      caveats_json  TEXT
    );

    CREATE TABLE IF NOT EXISTS comments (
      id            TEXT PRIMARY KEY,
      work_id       TEXT REFERENCES works(id) ON DELETE SET NULL,
      content       TEXT NOT NULL,
      sentiment     TEXT,
      keywords_json TEXT DEFAULT '[]',
      like_count    INTEGER,
      source_screenshot_id TEXT,
      created_at    INTEGER NOT NULL
    );

    CREATE TABLE IF NOT EXISTS scripts (
      id                 TEXT PRIMARY KEY,
      title              TEXT NOT NULL,
      body               TEXT NOT NULL,
      performance_guide  TEXT,
      cover_text         TEXT,
      publish_copy       TEXT,
      topics_json        TEXT DEFAULT '[]',
      scene              TEXT,
      emotion            TEXT,
      duration_sec       INTEGER,
      character_relation TEXT,
      intensity          TEXT,
      opening_style      TEXT,
      ending_hook        TEXT,
      target_audience    TEXT,
      category           TEXT,
      is_favorite        INTEGER DEFAULT 0,
      source             TEXT NOT NULL,
      source_work_id     TEXT,
      parent_script_id   TEXT,
      inspiration_session_id TEXT,
      created_at         INTEGER NOT NULL,
      updated_at         INTEGER NOT NULL,
      deleted_at         INTEGER
    );

    CREATE TABLE IF NOT EXISTS script_versions (
      id             TEXT PRIMARY KEY,
      script_id      TEXT NOT NULL REFERENCES scripts(id) ON DELETE CASCADE,
      version_no     INTEGER NOT NULL,
      snapshot_json  TEXT NOT NULL,
      change_summary TEXT,
      ai_request_id  TEXT,
      created_at     INTEGER NOT NULL
    );

    CREATE TABLE IF NOT EXISTS knowledge_items (
      id                TEXT PRIMARY KEY,
      category          TEXT NOT NULL,
      item_key          TEXT NOT NULL,
      statement         TEXT NOT NULL,
      effect_metric     TEXT,
      effect_size       REAL,
      direction         TEXT,
      sample_size       INTEGER NOT NULL,
      support_works_json TEXT,
      confidence        REAL NOT NULL,
      status            TEXT NOT NULL DEFAULT 'active',
      valid_from        INTEGER NOT NULL,
      last_confirmed_at INTEGER NOT NULL,
      half_life_days    REAL DEFAULT 90,
      generated_by      TEXT NOT NULL,
      created_at        INTEGER NOT NULL,
      updated_at        INTEGER NOT NULL,
      UNIQUE(category, item_key, effect_metric)
    );

    CREATE TABLE IF NOT EXISTS knowledge_evidence (
      id          TEXT PRIMARY KEY,
      knowledge_id TEXT NOT NULL REFERENCES knowledge_items(id) ON DELETE CASCADE,
      work_id     TEXT NOT NULL,
      snapshot_id TEXT,
      contribution REAL,
      note        TEXT
    );
    CREATE INDEX IF NOT EXISTS idx_kevidence ON knowledge_evidence(knowledge_id);

    CREATE TABLE IF NOT EXISTS inspiration_sessions (
      id             TEXT PRIMARY KEY,
      seed_text      TEXT NOT NULL,
      seed_keywords_json TEXT DEFAULT '[]',
      context_json   TEXT,
      memory_used_json TEXT,
      ai_request_id  TEXT,
      created_at     INTEGER NOT NULL
    );

    CREATE TABLE IF NOT EXISTS inspiration_options (
      id             TEXT PRIMARY KEY,
      session_id     TEXT NOT NULL REFERENCES inspiration_sessions(id) ON DELETE CASCADE,
      direction_name TEXT NOT NULL,
      style_tags_json TEXT,
      emotion        TEXT,
      relation       TEXT,
      suggested_duration_sec INTEGER,
      rationale      TEXT NOT NULL,
      grounding_json TEXT,
      confidence     REAL NOT NULL,
      is_selected    INTEGER DEFAULT 0,
      created_script_id TEXT
    );

    CREATE TABLE IF NOT EXISTS predictions (
      id                TEXT PRIMARY KEY,
      draft_json        TEXT NOT NULL,
      created_at        INTEGER NOT NULL,
      horizon           TEXT,
      plays_low         INTEGER, plays_high INTEGER,
      likes_low         INTEGER, likes_high INTEGER,
      comments_low      INTEGER, comments_high INTEGER,
      shares_low        INTEGER, shares_high INTEGER,
      followers_low     INTEGER, followers_high INTEGER,
      expected_plays    REAL,
      basis_json        TEXT NOT NULL,
      sample_size       INTEGER NOT NULL,
      confidence        REAL NOT NULL,
      confidence_level  TEXT NOT NULL,
      model_version     TEXT NOT NULL,
      status            TEXT NOT NULL DEFAULT 'pending'
    );
    CREATE INDEX IF NOT EXISTS idx_pred_status ON predictions(status, created_at DESC);

    CREATE TABLE IF NOT EXISTS prediction_actuals (
      id             TEXT PRIMARY KEY,
      prediction_id  TEXT NOT NULL REFERENCES predictions(id) ON DELETE CASCADE,
      work_id        TEXT NOT NULL,
      settled_at     INTEGER NOT NULL,
      actual_json    TEXT NOT NULL,
      hit_in_range_json TEXT NOT NULL,
      pct_error_json TEXT,
      bias_direction TEXT,
      note           TEXT
    );

    CREATE TABLE IF NOT EXISTS ai_requests (
      id            TEXT PRIMARY KEY,
      provider      TEXT NOT NULL,
      model         TEXT,
      purpose       TEXT NOT NULL,
      endpoint      TEXT,
      request_summary TEXT,
      prompt_tokens INTEGER,
      completion_tokens INTEGER,
      latency_ms    INTEGER,
      status        TEXT NOT NULL,
      http_code     INTEGER,
      error_message TEXT,
      created_at    INTEGER NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_ai_time ON ai_requests(created_at DESC);

    CREATE TABLE IF NOT EXISTS app_settings (
      key        TEXT PRIMARY KEY,
      value      TEXT,
      updated_at INTEGER NOT NULL
    );
    """
}
