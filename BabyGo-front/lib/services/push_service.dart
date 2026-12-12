import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import 'package:babygo_front/config/app_config.dart';
import 'package:babygo_front/services/executor_service.dart';
import 'package:babygo_front/utils/storage_util.dart';

/// 见证事件推送：前台 WebSocket 实时到达，断线自动重连。
///
/// 只接收「状态证据」（事件类型、关系 id、时间），不接收应用名或使用明细。
/// 后台被系统杀掉时 WebSocket 会断——事件仍会落库，下次进页面补拉即可；
/// 真正的后台即时推送需要接 APNs / 厂商推送（后端 device_token 表已预留）。
class PushService {
  static final PushService _instance = PushService._internal();
  factory PushService() => _instance;
  PushService._internal();

  WebSocket? _socket;
  Timer? _heartbeat;
  Timer? _retryTimer;
  int _retrySeconds = 2;
  bool _manualStop = false;
  String? _token;

  /// 收到事件时由 BondController 挂载回调，用于刷新页面数据。
  void Function(Map<String, dynamic>)? onEvent;

  bool get connected => _socket != null;

  void start() {
    if (kIsWeb) return;
    final token = StorageUtil().getToken();
    if (token == null || token.isEmpty) return;
    _manualStop = false;
    _token = token;
    _connect();
    // 有系统推送 SDK 时登记 token；未集成则静默跳过（不影响 WebSocket）。
    _registerSystemToken();
  }

  Future<void> _registerSystemToken() async {
    try {
      final executor = ExecutorService();
      final deviceToken = await executor.getPushToken();
      if (deviceToken == null || deviceToken.isEmpty) return;
      final platform = executor.isIOS ? 'ios' : (executor.isAndroid ? 'android' : '');
      if (platform.isEmpty) return;
      await registerDeviceToken(platform, deviceToken);
    } catch (_) {}
  }

  void stop() {
    _manualStop = true;
    _heartbeat?.cancel();
    _heartbeat = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    _socket?.close();
    _socket = null;
  }

  Future<void> _connect() async {
    final token = _token;
    if (_manualStop || token == null || token.isEmpty) return;
    try {
      final uri = Uri.parse(AppConfig.apiBaseUrl);
      final scheme = uri.scheme == 'https' ? 'wss' : 'ws';
      var path = uri.path;
      if (path.endsWith('/')) path = path.substring(0, path.length - 1);
      if (path.endsWith('/api')) path = path.substring(0, path.length - 4);
      final wsUri = Uri(
        scheme: scheme,
        host: uri.host,
        port: uri.port,
        path: '$path/ws/bond',
        queryParameters: {'token': token},
      );
      final socket = await WebSocket.connect(wsUri.toString());
      if (_manualStop) {
        socket.close();
        return;
      }
      _socket = socket;
      _retrySeconds = 2;
      socket.listen(
        _onMessage,
        onDone: _scheduleReconnect,
        onError: (_) => _scheduleReconnect(),
        cancelOnError: true,
      );
      _heartbeat?.cancel();
      _heartbeat = Timer.periodic(const Duration(seconds: 25), (_) {
        if (_socket != null) _socket!.add('ping');
      });
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _socket = null;
    _heartbeat?.cancel();
    _heartbeat = null;
    if (_manualStop) return;
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(seconds: _retrySeconds), _connect);
    _retrySeconds = (_retrySeconds * 2).clamp(2, 30);
  }

  void _onMessage(dynamic data) {
    try {
      final decoded = jsonDecode(data as String);
      if (decoded is! Map<String, dynamic>) return;
      final eventType = decoded['event_type']?.toString();
      if (eventType == null) return;
      onEvent?.call(decoded);
      Get.snackbar('自律动态', _label(eventType), snackPosition: SnackPosition.BOTTOM);
    } catch (_) {}
  }

  String _label(String eventType) {
    switch (eventType) {
      case 'logout':
        return '对方已登出，重新登录后承诺状态会继续可见';
      case 'login':
        return '对方重新登录了';
      case 'grant':
        return '本机授权状态有变化';
      case 'revoke':
        return '对方解除了本机限制';
      case 'service_off':
        return '守护服务已停止，请留意承诺状态';
      case 'uninstall':
        return '检测到应用被卸载';
      case 'breach':
        return '承诺中断';
      case 'fulfill':
        return '承诺已完成';
      case 'commitment_set':
        return '收到新的自律约定，请确认';
      case 'commitment_accepted':
        return '对方已确认约定';
      case 'credit_granted':
        return '获得时间币奖励';
      case 'redemption_reviewed':
        return '兑换申请已被处理';
      default:
        return '关系状态有更新';
    }
  }

  /// 系统推送 token 登记（APNs / 厂商推送接入后调用；当前 WebSocket 不依赖它）。
  Future<bool> registerDeviceToken(String platform, String deviceToken) async {
    final token = StorageUtil().getToken();
    if (token == null || token.isEmpty) return false;
    final client = HttpClient();
    try {
      final uri = Uri.parse('${AppConfig.apiBaseUrl}/device/token');
      final req = await client.postUrl(uri);
      req.headers
        ..set('Authorization', 'Bearer $token')
        ..set('Content-Type', 'application/json');
      req.write(jsonEncode({'platform': platform, 'token': deviceToken}));
      final resp = await req.close();
      return resp.statusCode == 201;
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  /// 登录/登出事件上报：让监督方看到「脱离过监督上下文」。
  /// 登出时 token 已被清空，所以允许传入登出前的 token。
  Future<void> reportIdentityEvent(String eventType, {String? tokenOverride}) async {
    if (eventType != 'login' && eventType != 'logout') return;
    final token = tokenOverride ?? StorageUtil().getToken();
    if (token == null || token.isEmpty) return;
    final client = HttpClient();
    try {
      final base = AppConfig.apiBaseUrl;
      final listUri = Uri.parse('$base/bond/mine');
      final listReq = await client.getUrl(listUri);
      listReq.headers.set('Authorization', 'Bearer $token');
      final listResp = await listReq.close();
      if (listResp.statusCode != 200) return;
      final listBody = await utf8.decoder.bind(listResp).join();
      final list = jsonDecode(listBody);
      if (list is! List) return;

      for (final item in list) {
        if (item is! Map) continue;
        final bondId = item['bond']?['id'];
        if (bondId == null) continue;
        final uri = Uri.parse('$base/bond/$bondId/event');
        final req = await client.postUrl(uri);
        req.headers
          ..set('Authorization', 'Bearer $token')
          ..set('Content-Type', 'application/json');
        req.write(jsonEncode({
          'event_type': eventType,
          'detail_json': '{"platform":"${defaultTargetPlatform.name}"}',
        }));
        await req.close();
      }
    } catch (_) {
      // 推送是增强能力，失败不能影响登录/登出主流程。
    } finally {
      client.close();
    }
  }
}
