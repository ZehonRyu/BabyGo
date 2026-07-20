import 'package:flutter/services.dart';
import 'package:babygo_front/config/app_config.dart';

/// 安卓设备管控：屏幕固定(LockTask) + 常亮 + 沉浸式。
/// 无 Device Owner 时，首次会弹出系统「屏幕固定」确认框，需用户点允许。
class DeviceLockService {
  static const MethodChannel _channel = MethodChannel('com.babygo.app/device_lock');

  static Future<bool> startFocusLock() async {
    if (!AppConfig.enableDeviceLock) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      return true;
    }
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      final ok = await _channel.invokeMethod<bool>('startLockTask') ?? false;
      await _channel.invokeMethod('keepScreenOn', {'enabled': true});
      return ok;
    } catch (e) {
      print('startFocusLock error: $e');
      return false;
    }
  }

  static Future<void> stopFocusLock() async {
    try {
      await SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.edgeToEdge,
        overlays: SystemUiOverlay.values,
      );
      if (AppConfig.enableDeviceLock) {
        await _channel.invokeMethod('stopLockTask');
        await _channel.invokeMethod('keepScreenOn', {'enabled': false});
      }
    } catch (e) {
      print('stopFocusLock error: $e');
    }
  }

  static Future<bool> isLockTaskActive() async {
    if (!AppConfig.enableDeviceLock) return false;
    try {
      return await _channel.invokeMethod<bool>('isLockTaskMode') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>> getDeviceInfo() async {
    if (!AppConfig.enableDeviceLock) {
      return {'platform': 'other', 'lockSupported': false};
    }
    try {
      final raw = await _channel.invokeMethod<Map>('getDeviceInfo');
      return Map<String, dynamic>.from(raw ?? {});
    } catch (_) {
      return {'platform': 'android', 'lockSupported': true};
    }
  }
}
