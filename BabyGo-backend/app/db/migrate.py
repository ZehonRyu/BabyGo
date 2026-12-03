"""Lightweight MySQL column/table ensure for iterative feature adds."""
from sqlalchemy import text
from sqlalchemy.engine import Engine


def _has_column(conn, table: str, column: str) -> bool:
    rows = conn.execute(
        text(
            """
            SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = DATABASE()
              AND TABLE_NAME = :table
              AND COLUMN_NAME = :column
            """
        ),
        {"table": table, "column": column},
    ).scalar()
    return bool(rows)


def _add_column(conn, table: str, column: str, ddl: str):
    if not _has_column(conn, table, column):
        conn.execute(text(f"ALTER TABLE `{table}` ADD COLUMN `{column}` {ddl}"))




def _has_table(conn, table: str) -> bool:
    rows = conn.execute(
        text(
            """
            SELECT COUNT(*) FROM information_schema.TABLES
            WHERE TABLE_SCHEMA = DATABASE()
              AND TABLE_NAME = :table
            """
        ),
        {"table": table},
    ).scalar()
    return bool(rows)


def _ensure_assistant_memory(conn):
    if _has_table(conn, "assistant_memory"):
        return
    conn.execute(
        text(
            """
            CREATE TABLE `assistant_memory` (
                `parent_id` INT NOT NULL,
                `recent` JSON NOT NULL,
                `aliases` JSON NOT NULL,
                `last_child_id` INT NULL,
                `updated_at` DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`parent_id`),
                CONSTRAINT `fk_assistant_memory_parent`
                    FOREIGN KEY (`parent_id`) REFERENCES `parent_user`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
            """
        )
    )


def ensure_runtime_schema(engine: Engine):
    with engine.begin() as conn:
        _ensure_assistant_memory(conn)
        _add_column(conn, "child_info", "gender", "VARCHAR(10) NULL COMMENT '性别 male/female/other'")
        _add_column(
            conn,
            "daily_check_record",
            "review_status",
            "INT NOT NULL DEFAULT 0 COMMENT '0自动通过 1待审 2已通过 3已拒绝'",
        )
        _add_column(
            conn,
            "daily_check_record",
            "pending_score",
            "DECIMAL(10,2) NOT NULL DEFAULT 0 COMMENT '待审积分'",
        )
        _add_column(
            conn,
            "daily_check_record",
            "parent_comment",
            "VARCHAR(255) NULL COMMENT '家长点评'",
        )
        _add_column(
            conn,
            "child_habit_setting",
            "require_review",
            "TINYINT(1) NOT NULL DEFAULT 0 COMMENT '打卡是否需家长审核'",
        )
        _add_column(
            conn,
            "promise_record",
            "kid_accepted",
            "TINYINT(1) NOT NULL DEFAULT 0 COMMENT '孩子是否已确认承诺'",
        )
        _add_column(
            conn,
            "promise_record",
            "kid_accepted_at",
            "DATETIME NULL",
        )
