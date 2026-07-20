import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:babygo_front/utils/storage_util.dart';

/// API / 运行环境配置。
class AppConfig {
  static const String _envUrl = String.fromEnvironment('API_BASE_URL');

  static const String lanHost = String.fromEnvironment(
    'LAN_HOST',
    defaultValue: '192.168.10.105',
  );

  static String get apiBaseUrl {
    try {
      final override = StorageUtil().getApiBaseUrlOverride();
      if (override != null && override.trim().isNotEmpty) {
        return override.trim();
      }
    } catch (_) {}

    if (_envUrl.isNotEmpty) return _envUrl;
    if (kIsWeb) return 'http://localhost:8000/api';
    try {
      if (Platform.isAndroid) {
        const useEmulator = bool.fromEnvironment('ANDROID_EMULATOR', defaultValue: false);
        if (useEmulator) return 'http://10.0.2.2:8000/api';
        return 'http://$lanHost:8000/api';
      }
      if (Platform.isIOS) {
        return 'http://$lanHost:8000/api';
      }
    } catch (_) {}
    return 'http://localhost:8000/api';
  }

  static bool get isAndroid {
    if (kIsWeb) return false;
    try {
      return Platform.isAndroid;
    } catch (_) {
      return false;
    }
  }

  static bool get enableDeviceLock => isAndroid;
}
