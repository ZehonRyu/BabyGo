import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 平台执行器：业务层只依赖这一套接口，锁 App / 查状态 / 查时长
/// 的具体实现按平台分派。iOS 走 Family Controls，Android 走 UsageStats，
/// web / 不支持的平台走 Mock，保证 UI 永远能跑。
///
/// 重要：监督方永远拿不到对方装了什么 App、玩了多久的明细。
/// 这里只输出「授权状态 / 承诺是否生效 / 聚合时长」这类状态证据。
class ExecutorService {
  static const MethodChannel _iosChannel = MethodChannel('com.babygo.app/screen_time');
  static const MethodChannel _androidChannel = MethodChannel('com.babygo.app/app_guard');

  static final ExecutorService _instance = ExecutorService._internal();
  factory ExecutorService() => _instance;
  ExecutorService._internal();

  bool get _isAndroid => !kIsWeb && Platform.isAndroid;
  bool get _isIOS => !kIsWeb && Platform.isIOS;

  /// UI 层据此选择「原生 picker（iOS）」还是「多选列表（Android）」。
  bool get isIOS => _isIOS;
  bool get isAndroid => _isAndroid;
  MethodChannel? get _channel => _isIOS ? _iosChannel : (_isAndroid ? _androidChannel : null);

  /// 平台是否原生支持「限制其他 App」。
  bool get supported => _isAndroid || _isIOS;

  Future<Map<String, dynamic>> _call(String method, [Map<String, dynamic>? args]) async {
    final ch = _channel;
    if (ch == null) return {'ok': false, 'reason': 'unsupported'};
    try {
      final raw = await ch.invokeMethod<Map<dynamic, dynamic>>(method, args ?? <String, dynamic>{});
      if (raw == null) return {'ok': false, 'reason': 'empty_response'};
      return raw.map((k, v) => MapEntry(k.toString(), v));
    } on MissingPluginException {
      return {'ok': false, 'reason': 'plugin_missing'};
    } on PlatformException catch (e) {
      return {'ok': false, 'reason': e.code, 'message': e.message};
    } catch (e) {
      return {'ok': false, 'reason': 'unknown', 'message': e.toString()};
    }
  }

  /// 权限状态：granted / denied / notDetermined / unsupported
  Future<String> authorizationStatus() async {
    if (!supported) return 'unsupported';
    final r = await _call('authorizationStatus');
    if (r['ok'] == true) return (r['status'] ?? 'notDetermined').toString();
    return 'denied';
  }

  /// 申请授权：iOS 弹 Family Controls 系统框（本人 Face ID 确认）；
  /// Android 跳「使用情况访问」设置页。
  Future<bool> requestAuthorization() async {
    if (!supported) return false;
    final r = await _call('requestAuthorization');
    return r['ok'] == true;
  }

  /// 生效一条承诺。rules 是 JSON 字符串，业务层不组装平台细节。
  /// iOS：把类别 token 加入 ManagedSettings shield；
  /// Android：启动前台服务轮询，命中则透明页拦截。
  Future<bool> applyCommitment(int commitmentId, String rulesJson) async {
    if (!supported) return false;
    // 规则必须是合法 JSON，避免把脏数据丢给原生层
    try {
      json.decode(rulesJson);
    } catch (_) {
      return false;
    }
    final r = await _call('applyCommitment', {
      'commitment_id': commitmentId,
      'rules': rulesJson,
    });
    return r['ok'] == true;
  }

  /// 解除承诺（本机执行层）。
  Future<bool> revokeCommitment(int commitmentId) async {
    if (!supported) return false;
    final r = await _call('revokeCommitment', {'commitment_id': commitmentId});
    return r['ok'] == true;
  }

  /// 当前生效的承诺 id 列表——监督方看到的是「是否生效」而不是使用明细。
  Future<List<int>> activeCommitments() async {
    if (!supported) return const [];
    final r = await _call('activeCommitments');
    if (r['ok'] != true) return const [];
    final raw = r['ids'];
    if (raw is! List) return const [];
    return raw.map((e) => int.tryParse(e.toString()) ?? 0).where((x) => x > 0).toList();
  }

  /// 聚合使用时长（分钟）。仅用于本机自律统计，不上传具体 App。
  Future<Map<String, int>> usageMinutes({int days = 1}) async {
    if (!supported) return {};
    final r = await _call('usageMinutes', {'days': days});
    if (r['ok'] != true) return {};
    final raw = r['minutes'];
    if (raw is! Map) return {};
    return raw.map((k, v) => MapEntry(k.toString(), int.tryParse(v.toString()) ?? 0));
  }

  /// Android：列出可安装的、用户可打开的应用（包名 + 名称），供勾选限制名单。
  /// iOS：返回空列表——iOS 用系统 FamilyActivityPicker，不给第三方看具体 App。
  Future<List<Map<String, dynamic>>> listInstalledApps() async {
    if (!_isAndroid) return const [];
    final r = await _call('listInstalledApps');
    if (r['ok'] != true) return const [];
    final raw = r['apps'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
        .toList();
  }

  /// 弹出系统原生的应用选择入口。
  /// iOS：FamilyActivityPicker，返回可直接放进 rules 的 selection JSON；
  /// Android：返回 null，由 Dart 侧的多选列表完成勾选。
  Future<String?> requestAppSelection() async {
    if (!_isIOS) return null;
    final r = await _call('requestAppSelection');
    if (r['ok'] != true) return null;
    final value = r['selection'];
    return value is String && value.isNotEmpty ? value : null;
  }

  /// 服务是否存活（Android 前台服务 / iOS 系统 shield 由 OS 保证）。
  Future<bool> guardAlive() async {
    if (!supported) return false;
    if (_isIOS) return true; // iOS shield 由系统强制，App 不在前台也生效
    final r = await _call('guardAlive');
    return r['ok'] == true;
  }

  /// 打开系统授权设置页（Android 用；iOS 只能引导到系统设置）。
  Future<void> openSettings() async {
    await _call('openSettings');
  }

  /// 获取系统推送 token（APNs / 厂商 SDK 已集成时返回，否则空字符串）。
  /// 前端据此决定是否登记到后端，未集成 SDK 时静默跳过。
  Future<String?> getPushToken() async {
    if (!supported) return null;
    final r = await _call('getPushToken');
    final token = r['token']?.toString() ?? '';
    return token.isEmpty ? null : token;
  }
}
