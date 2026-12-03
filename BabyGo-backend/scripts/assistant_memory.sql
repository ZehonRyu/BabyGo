-- 已有库补建小星记忆表。应用启动时 ensure_runtime_schema 也会自动执行。
USE babygo_db;

CREATE TABLE IF NOT EXISTS assistant_memory (
    parent_id INT NOT NULL,
    recent JSON NOT NULL,
    aliases JSON NOT NULL,
    last_child_id INT NULL,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (parent_id),
    CONSTRAINT fk_assistant_memory_parent FOREIGN KEY (parent_id) REFERENCES parent_user(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
