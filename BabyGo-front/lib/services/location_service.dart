import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';

import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/services/bond_service.dart';
import 'package:babygo_front/utils/storage_util.dart';

/// 位置上报：坐标是约定项，不是后台常驻监控。
///
/// 规则：
/// - 只给「被监督方」报——家庭关系里的孩子会话、独立账号的 ward；
///   对等关系两端互为监督者，所以两端都报自己的。
/// - 只有本期约定勾了 share_location 且已确认时才带坐标；
///   否则只发心跳（「这台设备还连着」），不发位置。
/// - 服务端只留最新一个坐标，不留轨迹；到期/关共享/结束关系时服务端会清掉。
/// - 权限没给就退化成纯心跳，绝不弹第二次对话框骚扰。
class LocationService extends GetxService {
  final StorageUtil _storage = StorageUtil();
  late final ApiService _api;
  late final BondService _bond;
  Timer? _timer;
  bool _permissionAsked = false;

  @override
  void onInit() {
    super.onInit();
    _api = Get.find<ApiService>();
    _bond = Get.find<BondService>();
    _timer = Timer.periodic(const Duration(minutes: 5), (_) => report());
    Timer(const Duration(seconds: 8), () => report());
  }

  @override
  void onClose() {
    _timer?.cancel();
    super.onClose();
  }

  Future<void> report() async {
    if (kIsWeb || _storage.getToken()?.isNotEmpty != true) return;
    try {
      final bonds = await _api.requestGetList('/bond/mine');
      Position? position;
      for (final item in bonds) {
        final map = Map<String, dynamic>.from(item as Map);
        if ((map['state'] ?? 'active').toString() != 'active') continue;
        final bond = Map<String, dynamic>.from(map['bond'] as Map? ?? {});
        final bid = bond['id'] is int ? bond['id'] as int : int.tryParse('${bond['id']}') ?? 0;
        if (bid == 0) continue;

        // 只给被监督方报坐标：peer 两端都是被监督者（互为监督），
        // family 只有 subject（孩子/独立被监督账号）报，家长端不报自己的位置。
        final kind = (bond['kind'] ?? 'peer').toString();
        final role = (map['role'] ?? '').toString();
        final isKidSession = _storage.getSessionRole() == 'kid';
        final isSupervised = kind == 'peer' || role == 'subject' || isKidSession;
        if (!isSupervised) continue;

        final cs = await _bond.commitments(bid);
        final active = cs.any((raw) {
          final m = Map<String, dynamic>.from(raw as Map);
          return (m['status'] ?? '').toString() == 'active' &&
              m['accepted'] == true &&
              m['share_location'] == true;
        });

        if (active) {
          position ??= await _locate();
          if (position != null) {
            await _bond.deviceHeartbeat(
              bid,
              lat: position.latitude,
              lng: position.longitude,
            );
            continue;
          }
        }
        // 没开共享、或拿不到定位：只报心跳，不带坐标
        await _bond.deviceHeartbeat(bid);
      }
    } catch (_) {
      // 定位失败不能影响正常心跳，静默降级
    }
  }

  Future<Position?> _locate() async {
    if (_permissionAsked == false) _permissionAsked = true;
    try {
      var service = await Geolocator.isLocationServiceEnabled();
      if (!service) return null;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 8),
        ),
      );
    } catch (_) {
      return null;
    }
  }
}
