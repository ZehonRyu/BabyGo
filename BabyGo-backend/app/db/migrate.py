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


def _ensure_bond_tables(conn):
    """自律契约（bond）相关表：关系、承诺、时间币、见证事件、兑换。"""
    tables = {
        "bond": """
            CREATE TABLE `bond` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `bond_type` VARCHAR(20) NOT NULL DEFAULT 'couple' COMMENT 'couple/family',
                `owner_id` INT NOT NULL COMMENT '监督方',
                `subject_type` VARCHAR(20) NOT NULL DEFAULT 'user' COMMENT 'user/child',
                `subject_id` INT NOT NULL COMMENT '被监督方id',
                `status` TINYINT(1) NOT NULL DEFAULT 1,
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                `updated_at` DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `idx_bond_owner` (`owner_id`),
                KEY `idx_bond_subject` (`subject_type`, `subject_id`),
                CONSTRAINT `fk_bond_owner` FOREIGN KEY (`owner_id`) REFERENCES `parent_user`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
        "commitment": """
            CREATE TABLE `commitment` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `bond_id` INT NOT NULL,
                `creator_id` INT NOT NULL COMMENT '设定方',
                `title` VARCHAR(100) NOT NULL,
                `rules_json` TEXT DEFAULT '{}',
                `status` VARCHAR(20) NOT NULL DEFAULT 'pending',
                `accepted` TINYINT(1) NOT NULL DEFAULT 0,
                `accepted_at` DATETIME NULL,
                `start_at` DATETIME NULL,
                `end_at` DATETIME NULL,
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                `updated_at` DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `idx_commitment_bond` (`bond_id`),
                CONSTRAINT `fk_commitment_bond` FOREIGN KEY (`bond_id`) REFERENCES `bond`(`id`) ON DELETE CASCADE,
                CONSTRAINT `fk_commitment_creator` FOREIGN KEY (`creator_id`) REFERENCES `parent_user`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
        "time_credit_account": """
            CREATE TABLE `time_credit_account` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `subject_type` VARCHAR(20) NOT NULL DEFAULT 'user',
                `subject_id` INT NOT NULL,
                `balance` INT NOT NULL DEFAULT 0 COMMENT '可用时间币（分钟）',
                `total_earned` INT NOT NULL DEFAULT 0,
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                `updated_at` DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                UNIQUE KEY `uq_credit_account` (`subject_type`, `subject_id`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
        "time_credit_flow": """
            CREATE TABLE `time_credit_flow` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `subject_type` VARCHAR(20) NOT NULL DEFAULT 'user',
                `subject_id` INT NOT NULL,
                `change_amount` INT NOT NULL,
                `balance_before` INT NOT NULL,
                `balance_after` INT NOT NULL,
                `change_type` VARCHAR(30) NOT NULL,
                `ref_type` VARCHAR(30) NULL,
                `ref_id` INT NULL,
                `description` VARCHAR(255) NULL,
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `idx_flow_subject` (`subject_type`, `subject_id`),
                KEY `idx_flow_created` (`created_at`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
        "bond_event": """
            CREATE TABLE `bond_event` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `bond_id` INT NOT NULL,
                `commitment_id` INT NULL,
                `event_type` VARCHAR(30) NOT NULL,
                `actor_type` VARCHAR(20) NOT NULL DEFAULT 'subject',
                `detail_json` TEXT DEFAULT '{}',
                `notified` TINYINT(1) NOT NULL DEFAULT 0,
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `idx_event_bond` (`bond_id`, `created_at`),
                CONSTRAINT `fk_event_bond` FOREIGN KEY (`bond_id`) REFERENCES `bond`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
        "redemption": """
            CREATE TABLE `redemption` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `bond_id` INT NOT NULL,
                `subject_type` VARCHAR(20) NOT NULL DEFAULT 'user',
                `subject_id` INT NOT NULL,
                `credit_amount` INT NOT NULL,
                `reward_type` VARCHAR(30) NOT NULL DEFAULT 'virtual',
                `reward_json` TEXT DEFAULT '{}',
                `status` VARCHAR(20) NOT NULL DEFAULT 'pending',
                `approver_id` INT NULL,
                `remark` VARCHAR(255) NULL,
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                `reviewed_at` DATETIME NULL,
                PRIMARY KEY (`id`),
                KEY `idx_redemption_bond` (`bond_id`, `status`),
                CONSTRAINT `fk_redemption_bond` FOREIGN KEY (`bond_id`) REFERENCES `bond`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
        "device_token": """
            CREATE TABLE `device_token` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `user_id` INT NOT NULL COMMENT '所属账号',
                `platform` VARCHAR(10) NOT NULL COMMENT 'ios/android',
                `token` VARCHAR(512) NOT NULL COMMENT 'APNs 或厂商推送 token',
                `last_seen_at` DATETIME DEFAULT CURRENT_TIMESTAMP COMMENT '最近心跳时间',
                `updated_at` DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                UNIQUE KEY `uk_device_token` (`user_id`, `platform`, `token`),
                KEY `idx_device_token_user` (`user_id`),
                CONSTRAINT `fk_device_token_user` FOREIGN KEY (`user_id`) REFERENCES `parent_user`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
        "bond_guardian": """
            CREATE TABLE `bond_guardian` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `bond_id` INT NOT NULL COMMENT '所属关系',
                `user_id` INT NOT NULL COMMENT '共同监督者账号',
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                UNIQUE KEY `uk_bond_guardian` (`bond_id`, `user_id`),
                KEY `idx_bond_guardian_user` (`user_id`),
                CONSTRAINT `fk_bond_guardian_bond` FOREIGN KEY (`bond_id`) REFERENCES `bond`(`id`) ON DELETE CASCADE,
                CONSTRAINT `fk_bond_guardian_user` FOREIGN KEY (`user_id`) REFERENCES `parent_user`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
        "bond_invite": """
            CREATE TABLE `bond_invite` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `code_hash` VARCHAR(64) NOT NULL COMMENT '邀请码哈希，明文不落库',
                `kind` VARCHAR(20) NOT NULL COMMENT 'guardian/subject',
                `bond_id` INT NULL COMMENT 'kind=guardian 时加入的关系',
                `target_user_id` INT NULL COMMENT 'kind=subject 时指定的被邀请账号',
                `created_by` INT NOT NULL COMMENT '发起人',
                `expires_at` DATETIME NOT NULL,
                `used_by` INT NULL,
                `used_at` DATETIME NULL,
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `idx_bond_invite_hash` (`code_hash`),
                CONSTRAINT `fk_bond_invite_bond` FOREIGN KEY (`bond_id`) REFERENCES `bond`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
    }
    for name, ddl in tables.items():
        if not _has_table(conn, name):
            conn.execute(text(ddl))


def _ensure_session_table(conn):
    """登录会话表：账号排他登录（家长身份全局唯一，儿童会话按 child 独立）。"""
    ddl = """
        CREATE TABLE `user_session` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `user_id` INT NOT NULL COMMENT '所属账号',
            `session_role` VARCHAR(20) NOT NULL DEFAULT 'parent' COMMENT 'parent/admin/kid',
            `child_id` INT NULL COMMENT '儿童会话对应的孩子档案id',
            `platform` VARCHAR(20) NULL COMMENT 'android/ios/web',
            `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
            `last_seen_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
            `revoked` TINYINT(1) NOT NULL DEFAULT 0,
            `revoked_reason` VARCHAR(50) NULL COMMENT 'replaced/logout/password_changed',
            `revoked_at` DATETIME NULL,
            PRIMARY KEY (`id`),
            KEY `idx_user_session_user` (`user_id`, `revoked`),
            KEY `idx_user_session_child` (`user_id`, `child_id`, `revoked`),
            CONSTRAINT `fk_user_session_user` FOREIGN KEY (`user_id`) REFERENCES `parent_user`(`id`) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    """
    if not _has_table(conn, "user_session"):
        conn.execute(text(ddl))


def _ensure_sms_code_table(conn):
    """短信验证码表：注册/登录共用的短期凭证。"""
    ddl = """
        CREATE TABLE `sms_code` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `phone` VARCHAR(20) NOT NULL,
            `purpose` VARCHAR(20) NOT NULL DEFAULT 'login' COMMENT 'login/register/reset',
            `code_hash` VARCHAR(64) NOT NULL COMMENT '验证码哈希，明文不落库',
            `attempts` INT NOT NULL DEFAULT 0,
            `used` TINYINT(1) NOT NULL DEFAULT 0,
            `expires_at` DATETIME NOT NULL,
            `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `idx_sms_phone` (`phone`, `purpose`, `created_at`),
            KEY `idx_sms_used` (`used`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    """
    if not _has_table(conn, "sms_code"):
        conn.execute(text(ddl))


def _ensure_bond_member_table(conn):
    """关系成员表：一段关系里的每个参与账号一行，权限判断的唯一来源。"""
    if _has_table(conn, "bond_member"):
        return
    conn.execute(
        text(
            """
            CREATE TABLE `bond_member` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `bond_id` INT NOT NULL COMMENT '所属关系',
                `user_id` INT NOT NULL COMMENT '参与账号',
                `role` VARCHAR(16) NOT NULL DEFAULT 'peer' COMMENT 'peer/guardian/ward',
                `state` VARCHAR(16) NOT NULL DEFAULT 'active' COMMENT 'active/pending/left',
                `invited_by` INT NULL,
                `joined_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                UNIQUE KEY `uk_bond_member` (`bond_id`, `user_id`),
                KEY `idx_bond_member_user` (`user_id`, `state`),
                CONSTRAINT `fk_bond_member_bond` FOREIGN KEY (`bond_id`) REFERENCES `bond`(`id`) ON DELETE CASCADE,
                CONSTRAINT `fk_bond_member_user` FOREIGN KEY (`user_id`) REFERENCES `parent_user`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
            """
        )
    )


def _has_index(conn, table: str, index: str) -> bool:
    rows = conn.execute(
        text(
            """
            SELECT COUNT(*) FROM information_schema.STATISTICS
            WHERE TABLE_SCHEMA = DATABASE()
              AND TABLE_NAME = :table
              AND INDEX_NAME = :index
            """
        ),
        {"table": table, "index": index},
    ).scalar()
    return bool(rows)


def _merge_peer_bonds(conn):
    """对等关系原本双向各存一条，合并成一条：保留小 id，另一条标记 merged_into。

    合并前把承诺、事件、兑换、邀请码全部改挂到保留的那条，否则历史数据会留在孤儿行上。
    """
    pairs = conn.execute(
        text(
            """
            SELECT a.id AS keep_id, b.id AS drop_id
            FROM `bond` a
            JOIN `bond` b
              ON b.bond_type = a.bond_type
             AND b.owner_id = a.subject_id
             AND b.subject_id = a.owner_id
             AND b.subject_type = 'user'
            WHERE a.kind = 'peer'
              AND a.subject_type = 'user'
              AND a.status = 1
              AND b.status = 1
              AND a.id < b.id
            """
        )
    ).fetchall()
    for keep_id, drop_id in pairs:
        for table in ("commitment", "bond_event", "redemption"):
            conn.execute(
                text(f"UPDATE `{table}` SET `bond_id` = :keep WHERE `bond_id` = :drop"),
                {"keep": keep_id, "drop": drop_id},
            )
        conn.execute(
            text("UPDATE `bond_invite` SET `bond_id` = :keep WHERE `bond_id` = :drop"),
            {"keep": keep_id, "drop": drop_id},
        )
        # 对等关系不该有 supervision 行，历史脏数据直接丢
        conn.execute(text("DELETE FROM `bond_guardian` WHERE `bond_id` = :drop"), {"drop": drop_id})
        conn.execute(
            text(
                "UPDATE `bond` SET `status` = 0, `state` = 'ended', `merged_into` = :keep "
                "WHERE `id` = :drop"
            ),
            {"keep": keep_id, "drop": drop_id},
        )


def _backfill_bond_members(conn):
    """按关系补齐成员行。幂等：唯一键 + INSERT IGNORE。"""
    if not _has_table(conn, "bond_member"):
        return
    # 主参与方：对等关系是 peer，家庭关系是 guardian
    conn.execute(
        text(
            """
            INSERT IGNORE INTO `bond_member` (`bond_id`, `user_id`, `role`, `state`)
            SELECT `id`, `owner_id`, IF(`kind` = 'peer', 'peer', 'guardian'), 'active'
            FROM `bond` WHERE `status` = 1
            """
        )
    )
    # 对端：对等关系是另一个 peer，家庭关系是独立账号的 ward（孩子档案没有账号，不占行）
    conn.execute(
        text(
            """
            INSERT IGNORE INTO `bond_member` (`bond_id`, `user_id`, `role`, `state`)
            SELECT `id`, `subject_id`, IF(`kind` = 'peer', 'peer', 'ward'), 'active'
            FROM `bond` WHERE `status` = 1 AND `subject_type` = 'user' AND `subject_id` > 0
            """
        )
    )
    # 旧表里的共同监督者并入成员表
    conn.execute(
        text(
            """
            INSERT IGNORE INTO `bond_member` (`bond_id`, `user_id`, `role`, `state`)
            SELECT g.`bond_id`, g.`user_id`, 'guardian', 'active'
            FROM `bond_guardian` g JOIN `bond` b ON b.`id` = g.`bond_id`
            WHERE b.`status` = 1
            """
        )
    )


def _backfill_credit_bond(conn):
    """时间币从「按人一本账」迁到「按关系一本账」。

    同一个人在同一段关系里的两个旧账户（对等关系两边各记了一份）合并余额到保留账户，
    流水一并改挂，保证历史可查。
    """
    if not _has_column(conn, "time_credit_account", "bond_id"):
        return
    rows = conn.execute(
        text(
            "SELECT `id`, `subject_type`, `subject_id`, `balance`, `total_earned` "
            "FROM `time_credit_account` WHERE `bond_id` IS NULL"
        )
    ).fetchall()
    groups = {}
    for acc_id, subject_type, subject_id, balance, earned in rows:
        if subject_type == "child":
            bond_id = conn.execute(
                text(
                    "SELECT `id` FROM `bond` WHERE `kind` = 'guardian' AND `subject_type` = 'child' "
                    "AND `subject_id` = :sid AND `status` = 1 ORDER BY `id` LIMIT 1"
                ),
                {"sid": subject_id},
            ).scalar()
        else:
            bond_id = conn.execute(
                text(
                    """
                    SELECT b.`id` FROM `bond` b
                    JOIN `bond_member` m ON m.`bond_id` = b.`id`
                    WHERE b.`status` = 1 AND m.`user_id` = :uid AND m.`state` = 'active'
                    ORDER BY (m.`role` = 'ward') DESC, b.`id` ASC
                    LIMIT 1
                    """
                ),
                {"uid": subject_id},
            ).scalar()
        if not bond_id:
            continue
        conn.execute(
            text("UPDATE `time_credit_account` SET `bond_id` = :b WHERE `id` = :i"),
            {"b": bond_id, "i": acc_id},
        )
        groups.setdefault(bond_id, []).append((acc_id, balance or 0, earned or 0))

    for bond_id, items in groups.items():
        keep_id = min(i[0] for i in items)
        total_balance = sum(i[1] for i in items)
        total_earned = sum(i[2] for i in items)
        conn.execute(
            text(
                "UPDATE `time_credit_account` SET `bond_id` = :b, `balance` = :bal, "
                "`total_earned` = :earn WHERE `id` = :i"
            ),
            {"b": bond_id, "bal": total_balance, "earn": total_earned, "i": keep_id},
        )
        for acc_id, _bal, _earn in items:
            if acc_id == keep_id:
                continue
            # 流水不删，只把归属关系补上，历史仍然按原来的 subject 可查
            conn.execute(text("DELETE FROM `time_credit_account` WHERE `id` = :i"), {"i": acc_id})

    conn.execute(
        text(
            """
            UPDATE `time_credit_flow` f
            JOIN `time_credit_account` a
              ON a.`subject_type` = f.`subject_type` AND a.`subject_id` = f.`subject_id`
            SET f.`bond_id` = a.`bond_id`
            WHERE f.`bond_id` IS NULL AND a.`bond_id` IS NOT NULL
            """
        )
    )


def _ensure_bond_semantics(conn):
    """关系模型收敛：一条关系 + 成员表；时间币按关系记账。"""
    _ensure_bond_member_table(conn)
    _add_column(conn, "bond", "kind", "VARCHAR(16) NOT NULL DEFAULT 'peer' COMMENT 'peer 对等 / guardian 不对等'")
    _add_column(conn, "bond", "state", "VARCHAR(16) NOT NULL DEFAULT 'active' COMMENT 'pending/active/rejected/ended'")
    _add_column(conn, "bond", "created_by", "INT NULL COMMENT '发起人'")
    _add_column(conn, "bond", "merged_into", "INT NULL COMMENT '合并后指向保留的关系'")
    _add_column(conn, "time_credit_account", "bond_id", "INT NULL COMMENT '所属关系'")
    _add_column(conn, "time_credit_flow", "bond_id", "INT NULL COMMENT '所属关系'")
    _add_column(conn, "redemption", "requester_id", "INT NULL COMMENT '申请人账号'")
    # 字段回填可以反复执行，幂等
    conn.execute(
        text("UPDATE `bond` SET `kind` = 'guardian' WHERE `bond_type` = 'family' AND `kind` <> 'guardian'")
    )
    conn.execute(
        text("UPDATE `bond` SET `kind` = 'peer' WHERE `bond_type` IN ('couple','friend') AND `kind` <> 'peer'")
    )
    conn.execute(text("UPDATE `bond` SET `created_by` = `owner_id` WHERE `created_by` IS NULL"))
    conn.execute(text("UPDATE `bond` SET `state` = 'ended' WHERE `status` = 0 AND `state` = 'active'"))

    _merge_peer_bonds(conn)
    _backfill_bond_members(conn)
    _backfill_credit_bond(conn)

    if not _has_index(conn, "time_credit_account", "uk_credit_bond"):
        conn.execute(
            text("ALTER TABLE `time_credit_account` ADD UNIQUE KEY `uk_credit_bond` (`bond_id`)")
        )


def ensure_runtime_schema(engine: Engine):
    with engine.begin() as conn:
        _ensure_assistant_memory(conn)
        _ensure_bond_tables(conn)
        _ensure_bond_semantics(conn)
        _ensure_session_table(conn)
        _ensure_sms_code_table(conn)
        _add_column(
            conn,
            "device_token",
            "last_seen_at",
            "DATETIME DEFAULT CURRENT_TIMESTAMP COMMENT '最近心跳时间'",
        )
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
        # 证据打卡：照片判定 + 监督者审核，老记录保持空值
        for column, ddl in (
            ("evidence_kind", "VARCHAR(16) NULL COMMENT 'photo/selfie/text'"),
            ("goal_id", "INT NULL COMMENT '证据挂靠的目标'"),
            ("commitment_id", "INT NULL COMMENT '证据挂靠的关系约定'"),
            ("promise_text", "TEXT NULL COMMENT '提交时的承诺快照'"),
            ("supervisor_type", "VARCHAR(16) NULL COMMENT 'parent/peer/none'"),
            ("supervisor_id", "INT NULL COMMENT '谁有权审核'"),
            ("ai_status", "VARCHAR(16) NOT NULL DEFAULT 'none' COMMENT 'pass/fail/uncertain/none'"),
            ("ai_confidence", "DECIMAL(5,2) NOT NULL DEFAULT 0 COMMENT 'AI 置信度'"),
            ("ai_reason", "VARCHAR(500) NULL COMMENT 'AI 判定理由'"),
            ("reward_kind", "VARCHAR(20) NOT NULL DEFAULT 'none' COMMENT 'child_star/virtual_star/none'"),
            ("auto_reward", "TINYINT(1) NOT NULL DEFAULT 0 COMMENT '监督者授权 AI 自动发奖'"),
            ("reviewer_id", "INT NULL COMMENT '最终审核人'"),
            ("reviewed_at", "DATETIME NULL COMMENT '审核时间'"),
        ):
            _add_column(conn, "daily_check_record", column, ddl)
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
        # 仅被监督账号标记：孩子用自己手机号注册后被家庭关系绑定，即不能再行使家长权限
        _add_column(
            conn,
            "parent_user",
            "supervised_only",
            "TINYINT(1) NOT NULL DEFAULT 0 COMMENT '仅被监督账号，不能行使家长权限'",
        )
        # 每个手机号最多 2 个儿童档案：把历史默认值 5 归一化到 2，后台配置页也显示正确值
        conn.execute(
            text(
                """
                UPDATE `system_config` SET `value` = '2'
                WHERE `key` = 'max_children_per_parent'
                  AND CAST(`value` AS UNSIGNED) > 2
                """
            )
        )
        _ensure_period_and_journal(conn)
        _ensure_goal_schema(conn)
        _ensure_joint_commitment(conn)


def _ensure_joint_commitment(conn):
    """共同约定：约定分共同/我的，双方各打卡；大人也有一份星星。"""
    _add_column(
        conn, "commitment", "mode",
        "VARCHAR(16) NOT NULL DEFAULT 'supervise' COMMENT 'supervise/joint/solo'",
    )
    _add_column(conn, "commitment", "end_requested_by",
                "INT NULL COMMENT '提出解除的一方'")
    _add_column(conn, "commitment", "end_requested_at", "DATETIME NULL")
    _add_column(conn, "parent_user", "available_score",
                "DECIMAL(10,2) NOT NULL DEFAULT 0 COMMENT '可用星星'")
    _add_column(conn, "parent_user", "total_score",
                "DECIMAL(10,2) NOT NULL DEFAULT 0 COMMENT '累计获得的星星'")
    if _has_table(conn, "commitment_check"):
        return
    conn.execute(text("""
        CREATE TABLE `commitment_check` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `bond_id` INT NOT NULL,
            `commitment_id` INT NOT NULL,
            `actor` VARCHAR(32) NOT NULL COMMENT 'user:12 / child:5 / guardian:12',
            `actor_name` VARCHAR(50) NULL,
            `check_date` DATETIME NOT NULL COMMENT '哪一天（当天 0 点）',
            `note` VARCHAR(200) NULL,
            `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            UNIQUE KEY `uk_check_actor_day` (`commitment_id`, `actor`, `check_date`),
            KEY `idx_check_bond_day` (`bond_id`, `check_date`),
            CONSTRAINT `fk_check_bond` FOREIGN KEY (`bond_id`) REFERENCES `bond`(`id`) ON DELETE CASCADE,
            CONSTRAINT `fk_check_commitment` FOREIGN KEY (`commitment_id`) REFERENCES `commitment`(`id`) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    """))


def _ensure_period_and_journal(conn):
    """按期结算、记录册、设备码、孩子设备状态、教练兑换。

    都是「关系会死」这一组设计的落点：约定要有期、一期要有页、设备要能授权、失联要能告知。
    """
    _add_column(conn, "commitment", "period_days", "INT NOT NULL DEFAULT 7 COMMENT '一期多少天'")
    _add_column(conn, "commitment", "period_start", "DATETIME NULL COMMENT '本期开始'")
    _add_column(conn, "commitment", "period_end", "DATETIME NULL COMMENT '本期结束'")
    _add_column(conn, "commitment", "round_no", "INT NOT NULL DEFAULT 1 COMMENT '第几期'")
    _add_column(conn, "commitment", "settled_at", "DATETIME NULL COMMENT '本期结算时间'")
    _add_column(conn, "commitment", "share_location",
                "TINYINT(1) NOT NULL DEFAULT 0 COMMENT '本期是否开启位置共享'")
    _add_column(conn, "commitment", "ai_auto_reward",
                "TINYINT(1) NOT NULL DEFAULT 0 COMMENT '监督者授权 AI 自动发虚拟星'")
    # 历史约定没有周期字段：按创建时间补一个 7 天期，已结束的不补
    conn.execute(
        text(
            """
            UPDATE `commitment`
            SET `period_start` = COALESCE(`start_at`, `created_at`),
                `period_end` = DATE_ADD(COALESCE(`start_at`, `created_at`), INTERVAL 7 DAY)
            WHERE `period_start` IS NULL AND `status` IN ('pending', 'active')
            """
        )
    )

    tables = {
        "bond_journal": """
            CREATE TABLE `bond_journal` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `bond_id` INT NOT NULL,
                `commitment_id` INT NULL,
                `round_no` INT NOT NULL DEFAULT 1,
                `title` VARCHAR(100) NULL,
                `period_start` DATETIME NULL,
                `period_end` DATETIME NULL,
                `total_days` INT NOT NULL DEFAULT 0,
                `owner_days` INT NOT NULL DEFAULT 0,
                `ward_days` INT NOT NULL DEFAULT 0,
                `passed` TINYINT(1) NOT NULL DEFAULT 0,
                `credit_minutes` INT NOT NULL DEFAULT 0,
                `summary_json` TEXT DEFAULT '{}',
                `note` VARCHAR(200) NULL,
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `idx_journal_bond` (`bond_id`, `created_at`),
                CONSTRAINT `fk_journal_bond` FOREIGN KEY (`bond_id`) REFERENCES `bond`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
        "device_code": """
            CREATE TABLE `device_code` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `code_hash` VARCHAR(64) NOT NULL COMMENT '设备码哈希，明文不落库',
                `bond_id` INT NOT NULL,
                `child_id` INT NOT NULL,
                `created_by` INT NOT NULL,
                `expires_at` DATETIME NOT NULL,
                `used_at` DATETIME NULL,
                `used_device` VARCHAR(80) NULL COMMENT '激活设备标识，只用于排他',
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `idx_device_code_hash` (`code_hash`),
                KEY `idx_device_code_child` (`child_id`),
                CONSTRAINT `fk_device_code_bond` FOREIGN KEY (`bond_id`) REFERENCES `bond`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
        "child_device": """
            CREATE TABLE `child_device` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `child_id` INT NOT NULL,
                `bond_id` INT NULL,
                `device_label` VARCHAR(60) NULL COMMENT '给家长看的设备名',
                `last_seen_at` DATETIME DEFAULT CURRENT_TIMESTAMP COMMENT '最后一次连上的时间',
                `last_lat` DECIMAL(10,7) NULL,
                `last_lng` DECIMAL(10,7) NULL,
                `last_location_text` VARCHAR(120) NULL COMMENT '服务端只留最新一条',
                `location_at` DATETIME NULL,
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                `updated_at` DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                UNIQUE KEY `uk_child_device` (`child_id`),
                CONSTRAINT `fk_child_device_child` FOREIGN KEY (`child_id`) REFERENCES `child_info`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
        "bond_device": """
            CREATE TABLE `bond_device` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `bond_id` INT NOT NULL,
                `member_user_id` INT NULL COMMENT '对等关系/独立账号成员',
                `child_id` INT NULL COMMENT '兼容旧数据：孩子档案 id',
                `device_label` VARCHAR(60) NULL COMMENT '给对方看的设备名',
                `last_seen_at` DATETIME DEFAULT CURRENT_TIMESTAMP COMMENT '最后一次连上的时间',
                `last_lat` DECIMAL(10,7) NULL,
                `last_lng` DECIMAL(10,7) NULL,
                `last_location_text` VARCHAR(120) NULL COMMENT '服务端只留最新一条',
                `location_at` DATETIME NULL,
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                `updated_at` DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                UNIQUE KEY `uk_bond_device_member` (`bond_id`, `member_user_id`),
                KEY `idx_bond_device_child` (`child_id`),
                CONSTRAINT `fk_bond_device_bond` FOREIGN KEY (`bond_id`) REFERENCES `bond`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
        "coach_redemption": """
            CREATE TABLE `coach_redemption` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `user_id` INT NOT NULL,
                `minutes` INT NOT NULL,
                `reward` VARCHAR(120) NULL,
                `status` VARCHAR(20) NOT NULL DEFAULT 'cooling',
                `cooling_until` DATETIME NOT NULL,
                `decided_at` DATETIME NULL,
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `idx_coach_redemption_user` (`user_id`, `status`),
                CONSTRAINT `fk_coach_redemption_user` FOREIGN KEY (`user_id`) REFERENCES `parent_user`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
        "coach_persona": """
            CREATE TABLE `coach_persona` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `user_id` INT NOT NULL,
                `name` VARCHAR(40) NOT NULL COMMENT '给教练起的名字',
                `style` VARCHAR(20) NOT NULL DEFAULT 'steady',
                `focus` VARCHAR(80) NULL COMMENT '关注领域',
                `avatar` VARCHAR(20) NOT NULL DEFAULT 'coach',
                `nudge_in_app` TINYINT(1) NOT NULL DEFAULT 1,
                `nudge_push` TINYINT(1) NOT NULL DEFAULT 0,
                `nudge_voice` TINYINT(1) NOT NULL DEFAULT 0,
                `nudge_photo` TINYINT(1) NOT NULL DEFAULT 0,
                `nudge_location` TINYINT(1) NOT NULL DEFAULT 0,
                `nudge_streak` TINYINT(1) NOT NULL DEFAULT 1,
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                `updated_at` DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `idx_coach_persona_user` (`user_id`),
                CONSTRAINT `fk_coach_persona_user` FOREIGN KEY (`user_id`) REFERENCES `parent_user`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
        "coach_goal": """
            CREATE TABLE `coach_goal` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `persona_id` INT NOT NULL,
                `user_id` INT NOT NULL,
                `title` VARCHAR(120) NOT NULL,
                `criteria` VARCHAR(300) NULL COMMENT '怎样算做到',
                `status` VARCHAR(20) NOT NULL DEFAULT 'active',
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                `updated_at` DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `idx_coach_goal_persona` (`persona_id`, `status`),
                CONSTRAINT `fk_coach_goal_persona` FOREIGN KEY (`persona_id`) REFERENCES `coach_persona`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
        "coach_plan": """
            CREATE TABLE `coach_plan` (
                `id` INT NOT NULL AUTO_INCREMENT,
                `user_id` INT NOT NULL,
                `persona_id` INT NULL COMMENT '哪一位教练安排的',
                `day` VARCHAR(10) NOT NULL COMMENT 'YYYY-MM-DD',
                `title` VARCHAR(120) NOT NULL,
                `done` TINYINT(1) NOT NULL DEFAULT 0,
                `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `idx_coach_plan_user_day` (`user_id`, `day`),
                KEY `idx_coach_plan_persona` (`persona_id`),
                CONSTRAINT `fk_coach_plan_user` FOREIGN KEY (`user_id`) REFERENCES `parent_user`(`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        """,
    }
    for name, ddl in tables.items():
        if not _has_table(conn, name):
            conn.execute(text(ddl))
    _migrate_child_device(conn)
    _ensure_subject_and_coach(conn)


def _ensure_goal_schema(conn):
    """目标这一层：goal 表 + task_config.goal_id + 老任务升格。

    以前「给孩子设目标」就是建一条 task_config，没有上层。现在补一层 goal，
    老任务按「谁的任务」归到一个目标下，打卡记录和星星一条都不用动。
    """
    if not _has_table(conn, "goal"):
        conn.execute(
            text(
                """
                CREATE TABLE `goal` (
                    `id` INT NOT NULL AUTO_INCREMENT,
                    `owner_id` INT NOT NULL COMMENT '谁建的',
                    `subject_type` VARCHAR(16) NOT NULL DEFAULT 'user' COMMENT 'user/child',
                    `subject_id` INT NOT NULL COMMENT '目标属于谁',
                    `title` VARCHAR(120) NOT NULL,
                    `why` VARCHAR(200) NULL COMMENT '为什么做',
                    `kind` VARCHAR(20) NOT NULL DEFAULT 'check' COMMENT 'check/focus',
                    `daily_target` INT NOT NULL DEFAULT 1,
                    `unit` VARCHAR(20) NOT NULL DEFAULT '次',
                    `times_per_week` INT NOT NULL DEFAULT 7,
                    `period_days` INT NOT NULL DEFAULT 7,
                    `reward_score` INT NOT NULL DEFAULT 0,
                    `status` VARCHAR(20) NOT NULL DEFAULT 'pending',
                    `confirm_mode` VARCHAR(10) NOT NULL DEFAULT 'self',
                    `confirmed_at` DATETIME NULL,
                    `start_at` DATETIME NULL,
                    `end_at` DATETIME NULL,
                    `source` VARCHAR(10) NOT NULL DEFAULT 'ai',
                    `persona_id` INT NULL,
                    `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
                    `updated_at` DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                    PRIMARY KEY (`id`),
                    KEY `idx_goal_owner` (`owner_id`),
                    KEY `idx_goal_subject` (`subject_type`, `subject_id`),
                    KEY `idx_goal_status` (`status`),
                    CONSTRAINT `fk_goal_owner` FOREIGN KEY (`owner_id`) REFERENCES `parent_user`(`id`) ON DELETE CASCADE
                ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
                """
            )
        )

    _add_column(conn, "task_config", "goal_id", "INT NULL COMMENT '所属目标'")
    _add_column(
        conn, "goal", "ai_auto_reward",
        "TINYINT(1) NOT NULL DEFAULT 0 COMMENT '监督者授权 AI 自动发虚拟星'",
    )
    if _has_column(conn, "task_config", "goal_id") and not _has_index(conn, "task_config", "idx_task_goal"):
        conn.execute(text("CREATE INDEX `idx_task_goal` ON `task_config` (`goal_id`)"))

    _migrate_tasks_to_goals(conn)


def _migrate_tasks_to_goals(conn):
    """老任务按「谁的任务」归成一个目标；不是一条任务一个目标，否则会撞上 3 个上限。"""
    rows = conn.execute(
        text(
            """
            SELECT parent_id, subject_type, subject_id,
                   COUNT(*) AS n, MAX(is_active) AS any_active
            FROM `task_config`
            WHERE goal_id IS NULL AND subject_id IS NOT NULL
            GROUP BY parent_id, subject_type, subject_id
            """
        )
    ).fetchall()
    if not rows:
        return
    for r in rows:
        status = "active" if str(r[4]) in ("1", "True", "true") else "paused"
        conn.execute(
            text(
                """
                INSERT INTO `goal`
                    (`owner_id`, `subject_type`, `subject_id`, `title`, `why`,
                     `kind`, `daily_target`, `unit`, `times_per_week`, `period_days`,
                     `status`, `confirm_mode`, `start_at`, `end_at`, `source`)
                VALUES (:owner, :stype, :sid, '原来设的这几件事',
                        '从之前的打卡任务接过来的，接着做就行',
                        'check', 1, '次', 7, 30, :status, 'self', NOW(), DATE_ADD(NOW(), INTERVAL 30 DAY), 'migrated')
                """
            ),
            {"owner": r[0], "stype": r[1] or "child", "sid": r[2], "status": status},
        )
        gid = conn.execute(text("SELECT LAST_INSERT_ID()")).scalar()
        conn.execute(
            text(
                """
                UPDATE `task_config` SET `goal_id` = :gid
                WHERE `parent_id` = :owner AND `subject_id` = :sid
                  AND COALESCE(`subject_type`, 'child') = :stype AND `goal_id` IS NULL
                """
            ),
            {"gid": gid, "owner": r[0], "sid": r[2], "stype": r[1] or "child"},
        )


def _ensure_subject_and_coach(conn):
    """打卡/番茄/任务/习惯从「只认孩子」改为「统一主体」。

    主体有两种：user（账号本人或搭档）、child（孩子档案）。
    child_id 保留作兼容列，老数据原样在，新数据自己用时 child_id 为空。
    """
    # 1. 加列
    for table in ("daily_check_record", "tomato_focus_record", "task_config", "child_habit_setting"):
        _add_column(conn, table, "subject_type",
                    "VARCHAR(16) NOT NULL DEFAULT 'child' COMMENT 'user/child'")
        _add_column(conn, table, "subject_id", "INT NULL COMMENT '统一主体 id'")
    _add_column(conn, "coach_plan", "persona_id", "INT NULL COMMENT '哪一位教练安排的'")

    # 2. 老数据回填：所有既有记录都属于孩子
    for table in ("daily_check_record", "tomato_focus_record", "task_config", "child_habit_setting"):
        conn.execute(text(f"""
            UPDATE `{table}` SET `subject_type` = 'child', `subject_id` = `child_id`
            WHERE `subject_id` IS NULL AND `child_id` IS NOT NULL
        """))

    # 3. 去掉 child_id 的非空约束与外键，新的「自己用」记录 child_id 才会是 NULL。
    #    InnoDB 的 MODIFY 会连带处理外键，需要按报错逐个忽略；用 information_schema 判断现状。
    for table, fk in (
        ("daily_check_record", "daily_check_record_ibfk_1"),
        ("tomato_focus_record", "tomato_focus_record_ibfk_1"),
        ("child_habit_setting", "child_habit_setting_ibfk_1"),
    ):
        has_fk = conn.execute(text("""
            SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS
            WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = :t
              AND CONSTRAINT_NAME = :fk AND CONSTRAINT_TYPE = 'FOREIGN KEY'
        """), {"t": table, "fk": fk}).scalar()
        if has_fk:
            conn.execute(text(f"ALTER TABLE `{table}` DROP FOREIGN KEY `{fk}`"))
        conn.execute(text(f"ALTER TABLE `{table}` MODIFY COLUMN `child_id` INT NULL"))

    # 4. 习惯设置唯一键从 child_id 换成 (subject_type, subject_id)
    has_old_uq = conn.execute(text("""
        SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'child_habit_setting'
          AND CONSTRAINT_NAME = 'uq_habit_child' AND CONSTRAINT_TYPE = 'UNIQUE'
    """)).scalar()
    if has_old_uq:
        conn.execute(text("ALTER TABLE `child_habit_setting` DROP INDEX `uq_habit_child`"))
    has_new_uq = conn.execute(text("""
        SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'child_habit_setting'
          AND CONSTRAINT_NAME = 'uq_habit_subject' AND CONSTRAINT_TYPE = 'UNIQUE'
    """)).scalar()
    if not has_new_uq:
        conn.execute(text("""
            ALTER TABLE `child_habit_setting`
            ADD UNIQUE KEY `uq_habit_subject` (`subject_type`, `subject_id`)
        """))

    # 5. 加索引，查询按主体走
    for table in ("daily_check_record", "tomato_focus_record", "task_config", "child_habit_setting"):
        idx = f"idx_{table}_subject"
        exists = conn.execute(text("""
            SELECT COUNT(*) FROM information_schema.STATISTICS
            WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = :t AND INDEX_NAME = :i
        """), {"t": table, "i": idx}).scalar()
        if not exists:
            conn.execute(text(
                f"ALTER TABLE `{table}` ADD KEY `{idx}` (`subject_type`, `subject_id`)"
            ))

    # 6. 默认教练：每个账号第一次进来就有一个，不用先 DIY
    conn.execute(text("""
        INSERT INTO `coach_persona` (`user_id`, `name`, `style`, `focus`, `avatar`)
        SELECT u.id, '小陪练', 'steady', NULL, 'coach'
        FROM `parent_user` u
        WHERE NOT EXISTS (
            SELECT 1 FROM `coach_persona` p WHERE p.user_id = u.id
        )
    """))
    # 老计划挂到默认教练名下
    conn.execute(text("""
        UPDATE `coach_plan` p
        JOIN `coach_persona` c ON c.user_id = p.user_id
        SET p.persona_id = c.id
        WHERE p.persona_id IS NULL
    """))


def _migrate_child_device(conn):
    """旧设备状态搬家到按成员记账的新表。

    旧表 child_device 只认孩子档案；新表 bond_device 按 (bond, 成员) 认人，
    这样对等关系里 A、B 才能各有一份状态、互相看对方的。
    """
    if not _has_table(conn, "child_device") or not _has_table(conn, "bond_device"):
        return
    rows = conn.execute(text("""
        SELECT d.child_id, d.bond_id, d.device_label, d.last_seen_at,
               d.last_lat, d.last_lng, d.last_location_text, d.location_at,
               d.created_at, d.updated_at
        FROM child_device d
        WHERE d.bond_id IS NOT NULL
          AND NOT EXISTS (
              SELECT 1 FROM bond_device b
              WHERE b.bond_id = d.bond_id AND b.child_id = d.child_id
          )
    """)).fetchall()
    for r in rows:
        conn.execute(text("""
            INSERT INTO bond_device
                (bond_id, child_id, device_label, last_seen_at, last_lat, last_lng,
                 last_location_text, location_at, created_at, updated_at)
            VALUES
                (:bond_id, :child_id, :device_label, :last_seen_at, :last_lat, :last_lng,
                 :last_location_text, :location_at, :created_at, :updated_at)
        """), dict(r._mapping))
