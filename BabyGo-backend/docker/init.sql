CREATE DATABASE IF NOT EXISTS babygo_db DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

USE babygo_db;

CREATE TABLE IF NOT EXISTS parent_user (
    id INT AUTO_INCREMENT PRIMARY KEY,
    phone VARCHAR(20) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    nickname VARCHAR(50) DEFAULT '家长',
    avatar_url VARCHAR(500),
    openid VARCHAR(100) UNIQUE,
    status BOOLEAN DEFAULT TRUE,
    is_admin BOOLEAN DEFAULT FALSE,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    last_login_at DATETIME,
    INDEX idx_phone (phone),
    INDEX idx_status (status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS child_info (
    id INT AUTO_INCREMENT PRIMARY KEY,
    parent_id INT NOT NULL,
    name VARCHAR(50) NOT NULL,
    age INT,
    avatar_url VARCHAR(500),
    available_score DECIMAL(10,2) DEFAULT 0.00,
    total_score DECIMAL(10,2) DEFAULT 0.00,
    status BOOLEAN DEFAULT TRUE,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_parent_id (parent_id),
    INDEX idx_status (status),
    FOREIGN KEY (parent_id) REFERENCES parent_user(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS task_config (
    id INT AUTO_INCREMENT PRIMARY KEY,
    parent_id INT NOT NULL,
    child_id INT,
    task_name VARCHAR(100) NOT NULL,
    task_type VARCHAR(30) NOT NULL,
    cycle_type VARCHAR(20) DEFAULT 'daily',
    reward_score DECIMAL(10,2) DEFAULT 0.00,
    penalty_score DECIMAL(10,2) DEFAULT 0.00,
    description TEXT,
    is_active BOOLEAN DEFAULT TRUE,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_parent_id (parent_id),
    INDEX idx_child_id (child_id),
    INDEX idx_task_type (task_type),
    INDEX idx_is_active (is_active),
    FOREIGN KEY (parent_id) REFERENCES parent_user(id) ON DELETE CASCADE,
    FOREIGN KEY (child_id) REFERENCES child_info(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS daily_check_record (
    id INT AUTO_INCREMENT PRIMARY KEY,
    child_id INT NOT NULL,
    task_id INT,
    check_type VARCHAR(30) NOT NULL,
    content TEXT,
    image_urls VARCHAR(1000),
    check_time DATETIME DEFAULT CURRENT_TIMESTAMP,
    score_change DECIMAL(10,2) DEFAULT 0.00,
    is_synced BOOLEAN DEFAULT TRUE,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_child_id (child_id),
    INDEX idx_task_id (task_id),
    INDEX idx_check_type (check_type),
    INDEX idx_check_time (check_time),
    FOREIGN KEY (child_id) REFERENCES child_info(id) ON DELETE CASCADE,
    FOREIGN KEY (task_id) REFERENCES task_config(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS tomato_focus_record (
    id INT AUTO_INCREMENT PRIMARY KEY,
    child_id INT NOT NULL,
    task_id INT,
    start_time DATETIME NOT NULL,
    plan_end_time DATETIME NOT NULL,
    real_end_time DATETIME,
    focus_status TINYINT DEFAULT 1,
    score DECIMAL(10,2) DEFAULT 0.00,
    device_type VARCHAR(20),
    lock_status BOOLEAN DEFAULT FALSE,
    is_synced BOOLEAN DEFAULT TRUE,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_child_id (child_id),
    INDEX idx_task_id (task_id),
    INDEX idx_start_time (start_time),
    INDEX idx_focus_status (focus_status),
    INDEX idx_lock_status (lock_status),
    FOREIGN KEY (child_id) REFERENCES child_info(id) ON DELETE CASCADE,
    FOREIGN KEY (task_id) REFERENCES task_config(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS reward_config (
    id INT AUTO_INCREMENT PRIMARY KEY,
    parent_id INT NOT NULL,
    reward_name VARCHAR(100) NOT NULL,
    required_score DECIMAL(10,2) NOT NULL,
    description TEXT,
    is_active BOOLEAN DEFAULT TRUE,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_parent_id (parent_id),
    INDEX idx_is_active (is_active),
    FOREIGN KEY (parent_id) REFERENCES parent_user(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS reward_exchange (
    id INT AUTO_INCREMENT PRIMARY KEY,
    child_id INT NOT NULL,
    reward_id INT NOT NULL,
    status TINYINT DEFAULT 1,
    apply_time DATETIME DEFAULT CURRENT_TIMESTAMP,
    approve_time DATETIME,
    remark TEXT,
    INDEX idx_child_id (child_id),
    INDEX idx_reward_id (reward_id),
    INDEX idx_status (status),
    INDEX idx_apply_time (apply_time),
    FOREIGN KEY (child_id) REFERENCES child_info(id) ON DELETE CASCADE,
    FOREIGN KEY (reward_id) REFERENCES reward_config(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS score_flow (
    id INT AUTO_INCREMENT PRIMARY KEY,
    child_id INT NOT NULL,
    change_type VARCHAR(30) NOT NULL,
    change_amount DECIMAL(10,2) NOT NULL,
    balance_before DECIMAL(10,2) NOT NULL,
    balance_after DECIMAL(10,2) NOT NULL,
    related_type VARCHAR(30),
    related_id INT,
    description VARCHAR(500),
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_child_id (child_id),
    INDEX idx_change_type (change_type),
    INDEX idx_created_at (created_at),
    FOREIGN KEY (child_id) REFERENCES child_info(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS promise_record (
    id INT AUTO_INCREMENT PRIMARY KEY,
    parent_id INT NOT NULL,
    child_id INT NOT NULL,
    title VARCHAR(200) NOT NULL,
    content TEXT NOT NULL,
    reward_rule TEXT,
    penalty_rule TEXT,
    signature_image VARCHAR(500),
    status TINYINT DEFAULT 1,
    start_date DATETIME,
    end_date DATETIME,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_parent_id (parent_id),
    INDEX idx_child_id (child_id),
    INDEX idx_status (status),
    FOREIGN KEY (parent_id) REFERENCES parent_user(id) ON DELETE CASCADE,
    FOREIGN KEY (child_id) REFERENCES child_info(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;


CREATE TABLE IF NOT EXISTS assistant_memory (
    parent_id INT NOT NULL,
    recent JSON NOT NULL,
    aliases JSON NOT NULL,
    last_child_id INT NULL,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (parent_id),
    CONSTRAINT fk_assistant_memory_parent FOREIGN KEY (parent_id) REFERENCES parent_user(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT INTO parent_user (phone, password_hash, nickname, is_admin) VALUES 
-- 默认管理员，密码 123456（哈希由后端 get_password_hash 生成）
('13800138000', '$pbkdf2-sha256$29000$7n0vxbjX.l9rLcUYwzindA$y5Z8ngt0z.5/JI/oG0CrsCraeCVYaA8trik.VQXDPgA', '管理员', TRUE);
