INSERT INTO system_config(`key`, value, description) VALUES
('app_latest_version','1.2.0','v'),
('app_latest_build','3','b'),
('app_min_supported_build','1','m'),
('app_force_update','false','f'),
('app_apk_url','','u'),
('app_release_notes','小星权限与专注流、打卡补齐、自动更新','n')
ON DUPLICATE KEY UPDATE value=VALUES(value);
SELECT `key`, value FROM system_config WHERE `key` LIKE 'app_%';
