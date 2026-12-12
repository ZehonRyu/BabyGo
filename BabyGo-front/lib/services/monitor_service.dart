import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/services/executor_service.dart';
import 'package:babygo_front/services/storage_monitor.dart';
import 'package:babygo_front/utils/storage_util.dart';

/// 前台巡检：App 从后台回到前台时，检测本机授权/守护状态是否掉线。
///
/// 为什么是「回前台巡检」而不是「事件瞬间上报」：
/// - 用户去系统设置撤销授权 / 关掉守护服务时，App 不在前台，代码无法执行；
/// - 卸载后 App 代码不存在，更无法自报（卸载由服务端心跳超时推断）。
/// 因此可靠做法是：每次回到前台比对上次快照，一旦发现 active 承诺下
/// 授权被撤销或守护停止，立即补报 revoke / service_off 给监督方。
class MonitorService extends GetxService with WidgetsBindingObserver {
  final ExecutorService _executor = ExecutorService();
  final StorageUtil _storage = StorageUtil();
  final StorageMonitor _monitorStore = StorageMonitor();
  late final ApiService _api;

  Timer? _heartbeat;
  bool _bound = false;

  @override
  void onInit() {
    super.onInit();
    _api = Get.find<ApiService>();
    WidgetsBinding.instance.addObserver(this);
    _bound = true;
    _startHeartbeat();
    // 启动后延迟巡检一次（等登录态与关系加载完成）
    Timer(const Duration(seconds: 5), () => checkNow());
  }

  @override
  void onClose() {
    if (_bound) WidgetsBinding.instance.removeObserver(this);
    _heartbeat?.cancel();
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      checkNow();
      _api.deviceHeartbeat().catchError((_) {});
    }
  }

  void _startHeartbeat() {
    _heartbeat?.cancel();
    // 每 5 分钟一次心跳；服务端 24h 无心跳且名下有 active 承诺才推断离线
    _heartbeat = Timer.periodic(const Duration(minutes: 5), (_) {
      if (kIsWeb) return;
      if (_storage.getToken()?.isNotEmpty != true) return;
      _api.deviceHeartbeat().catchError((_) {});
    });
  }

  /// 巡检一次：只在「被监督方」设备上有意义（监督方不锁自己）。
  Future<void> checkNow() async {
    if (kIsWeb || !_executor.supported) return;
    if (_storage.getToken()?.isNotEmpty != true) return;
    try {
      final bonds = await _api.requestGetList('/bond/mine');
      for (final item in bonds) {
        final map = Map<String, dynamic>.from(item as Map);
        final role = (map['role'] ?? '').toString();
        if (role != 'subject') continue; // 只巡检被监督方

        final bondId = map['bond']?['id'];
        if (bondId == null) continue;
        final bid = bondId is int ? bondId : int.tryParse('$bondId') ?? 0;
        if (bid == 0) continue;

        final commitments = await _api.requestGetList('/bond/$bid/commitments');
        final active = commitments.where((c) {
          final m = Map<String, dynamic>.from(c as Map);
          return (m['status'] ?? '').toString() == 'active' && m['accepted'] == true;
        }).toList();
        if (active.isEmpty) continue;

        await _checkAuthorization(bid, active);
        await _checkGuard(bid, active);
      }
    } catch (_) {
      // 巡检是增强能力，任何失败都不影响主流程
    }
  }

  Future<void> _checkAuthorization(int bondId, List<dynamic> active) async {
    final status = await _executor.authorizationStatus();
    final prev = _monitorStore.getAuthStatus();
    _monitorStore.setAuthStatus(status);

    // 之前可用，现在不是 granted → 授权被撤销
    if (prev == 'granted' && status != 'granted') {
      await _reportOnce(bondId, 'revoke', {'from': prev, 'to': status});
    }
  }

  Future<void> _checkGuard(int bondId, List<dynamic> active) async {
    if (_executor.isIOS) return; // iOS shield 由系统强制，不会「服务停止」
    final alive = await _executor.guardAlive();
    final prev = _monitorStore.getGuardAlive();
    _monitorStore.setGuardAlive(alive);

    if (prev == true && alive == false) {
      await _reportOnce(bondId, 'service_off', {'reason': 'guard_service_stopped'});
    }
  }

  /// 同一事件同一关系只报一次（避免反复回前台重复上报）；恢复健康后清除标记。
  Future<void> _reportOnce(int bondId, String eventType, Map<String, dynamic> detail) async {
    if (_monitorStore.wasReported(bondId, eventType)) return;
    try {
      await _api.requestPost('/bond/$bondId/event', data: {
        'event_type': eventType,
        'detail_json': detail,
      });
      _monitorStore.markReported(bondId, eventType);
    } catch (_) {}
  }
}
