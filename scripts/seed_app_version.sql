INSERT INTO system_config(`key`, value, description) VALUES
('app_latest_version','1.1.0','v'),
('app_latest_build','2','b'),
('app_min_supported_build','1','m'),
('app_force_update','false','f'),
('app_apk_url','http://192.168.10.105:8088/app-release.apk','u'),
('app_release_notes','UI JWT kid-lock settings update size-fix','n')
ON DUPLICATE KEY UPDATE value=VALUES(value);
SELECT `key`, value FROM system_config WHERE `key` LIKE 'app_%';
