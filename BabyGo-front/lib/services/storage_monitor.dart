import 'package:hive/hive.dart';

/// 巡检状态本地快照：只存「上次授权/守护是否正常」及「某事件是否已上报」，
/// 用于回前台时对比检测掉线，避免重复上报。不含任何使用明细。
class StorageMonitor {
  final Box _box = Hive.box('settings_box');

  String? getAuthStatus() => _box.get('monitor_auth_status') as String?;

  void setAuthStatus(String status) => _box.put('monitor_auth_status', status);

  bool? getGuardAlive() => _box.get('monitor_guard_alive') as bool?;

  void setGuardAlive(bool alive) => _box.put('monitor_guard_alive', alive);

  bool wasReported(int bondId, String eventType) =>
      _box.get('monitor_reported_${bondId}_$eventType', defaultValue: false) == true;

  void markReported(int bondId, String eventType) =>
      _box.put('monitor_reported_${bondId}_$eventType', true);

  void clearReported(int bondId, String eventType) =>
      _box.delete('monitor_reported_${bondId}_$eventType');
}
