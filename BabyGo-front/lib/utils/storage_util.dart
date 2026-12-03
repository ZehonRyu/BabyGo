import 'package:hive/hive.dart';

class StorageUtil {
  final Box _userBox = Hive.box('user_box');
  final Box _settingsBox = Hive.box('settings_box');

  String? getToken() => _userBox.get('token');

  void saveToken(String token) => _userBox.put('token', token);

  Map<String, dynamic>? getUser() {
    final data = _userBox.get('user');
    if (data == null) return null;
    return Map<String, dynamic>.from(data);
  }

  void saveUser(Map<String, dynamic> user) => _userBox.put('user', user);

  String? getRole() => _userBox.get('role');

  void saveRole(String role) => _userBox.put('role', role);

  String? getSessionRole() => _userBox.get('session_role');

  void saveSessionRole(String? role) {
    if (role == null || role.isEmpty) {
      _userBox.delete('session_role');
    } else {
      _userBox.put('session_role', role);
    }
  }


  Map<String, dynamic>? getCurrentChild() {
    final data = _userBox.get('current_child');
    if (data == null) return null;
    return Map<String, dynamic>.from(data);
  }

  void saveCurrentChild(Map<String, dynamic>? child) {
    if (child == null || child.isEmpty) {
      _userBox.delete('current_child');
    } else {
      _userBox.put('current_child', child);
    }
  }

  String? getRefreshToken() => _userBox.get('refresh_token');

  void saveRefreshToken(String? token) {
    if (token == null || token.isEmpty) {
      _userBox.delete('refresh_token');
    } else {
      _userBox.put('refresh_token', token);
    }
  }

  int? getTokenExpiresAt() => _userBox.get('token_expires_at');

  void saveTokenExpiresAt(int? epochMs) {
    if (epochMs == null) {
      _userBox.delete('token_expires_at');
    } else {
      _userBox.put('token_expires_at', epochMs);
    }
  }

  /// 登出时清理会话，保留本地设置（API 地址、儿童锁等）
  void clearSession() {
    _userBox.delete('token');
    _userBox.delete('refresh_token');
    _userBox.delete('token_expires_at');
    _userBox.delete('user');
    _userBox.delete('role');
    _userBox.delete('session_role');
    _userBox.delete('current_child');
  }

  void clear() => clearSession();

  String? getApiBaseUrlOverride() => _settingsBox.get('api_base_url');

  void saveApiBaseUrlOverride(String? url) {
    if (url == null || url.isEmpty) {
      _settingsBox.delete('api_base_url');
    } else {
      _settingsBox.put('api_base_url', url);
    }
  }

  bool getKidExitLockEnabled() => _settingsBox.get('kid_exit_lock', defaultValue: true) == true;

  void saveKidExitLockEnabled(bool enabled) => _settingsBox.put('kid_exit_lock', enabled);
}
