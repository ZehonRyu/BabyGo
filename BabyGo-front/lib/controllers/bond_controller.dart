import 'dart:async';
import 'dart:convert';

import 'package:get/get.dart';
import 'package:babygo_front/services/bond_service.dart';
import 'package:babygo_front/services/executor_service.dart';
import 'package:babygo_front/services/push_service.dart';
import 'package:babygo_front/utils/storage_util.dart';

class BondController extends GetxController {
  final BondService _service = Get.find();
  final ExecutorService _executor = ExecutorService();
  final StorageUtil _storage = StorageUtil();

  final RxList<dynamic> bonds = <dynamic>[].obs;
  final RxMap<String, dynamic> currentBond = <String, dynamic>{}.obs;
  final RxList<dynamic> commitments = <dynamic>[].obs;
  final RxList<dynamic> flows = <dynamic>[].obs;
  final RxList<dynamic> events = <dynamic>[].obs;
  final RxList<dynamic> redemptions = <dynamic>[].obs;
  final RxMap<String, dynamic> account = <String, dynamic>{}.obs;
  /// 两个人各自的星星：一起自律页顶上那两枚。
  final RxMap<String, dynamic> stars = <String, dynamic>{}.obs;
  final RxBool loading = false.obs;

  /// 当前关系里的 bond 节点；没有关系时是 null，调用方不用再判一次。
  Map? get _bondNode {
    final node = currentBond['bond'];
    return node is Map ? node : null;
  }

  /// 关系列表为空时返回 0，不能直接下标取——否则一进页面就把 AppBar 打崩。
  int get currentBondId {
    final raw = _bondNode?['id'];
    if (raw is int) return raw;
    return int.tryParse('${raw ?? 0}') ?? 0;
  }

  String get subjectType => (_bondNode?['subject_type'] ?? 'user').toString();

  int get subjectId {
    final raw = _bondNode?['subject_id'];
    if (raw is int) return raw;
    return int.tryParse('${raw ?? 0}') ?? 0;
  }
  String get myRole => (currentBond['role'] ?? 'subject').toString();
  bool get isSupervisor => myRole == 'owner';

  /// 对方在服务端的 id。用来判断一条约定「是谁定的」——
  /// 对等关系里两端都是 owner，光看角色分不出发起方。
  int? get peerId {
    final raw = currentBond['peer_id'];
    if (raw is int) return raw;
    return int.tryParse('${raw ?? ''}');
  }

  /// 这段关系还没生效：对等关系里必须对方确认。
  bool get isPending => (currentBond['state'] ?? 'active').toString() == 'pending';
  /// 等的是我点头，而不是对方。
  bool get awaitingMe => currentBond['awaiting_me'] == true;
  String get peerName => (currentBond['peer_name'] ?? '对方').toString();

  // 不在全局绑定阶段自动加载（此时可能未登录）；由页面 initState 触发。

  @override
  void onInit() {
    super.onInit();
    // 收到实时事件后立即补拉详情；事件本身只带状态证据，不带明细。
    PushService().onEvent = (payload) {
      if (currentBondId > 0) refreshDetail();
    };
  }

  @override
  void onClose() {
    PushService().onEvent = null;
    super.onClose();
  }

  Future<void> refreshBonds() async {
    loading.value = true;
    try {
      bonds.value = await _service.myBonds();
      if (bonds.isNotEmpty) {
        await selectBond(_pickDefaultBond());
      } else {
        currentBond.value = {};
      }
    } catch (_) {
      bonds.clear();
    } finally {
      loading.value = false;
    }
  }

  Map<String, dynamic> _pickDefaultBond() {
    // 有待我点头的关系，先看它——否则用户根本不知道该点同意
    for (final b in bonds) {
      final map = Map<String, dynamic>.from(b as Map);
      if (map['awaiting_me'] == true) return map;
    }
    final savedId = _storage.getSelectedBondId();
    if (savedId != null) {
      for (final b in bonds) {
        final map = Map<String, dynamic>.from(b as Map);
        if (map['bond']?['id'] == savedId) return map;
      }
    }
    return Map<String, dynamic>.from(bonds.first as Map);
  }

  Future<void> selectBond(Map<String, dynamic> bondView) async {
    currentBond.value = bondView;
    _storage.saveSelectedBondId(bondView['bond']?['id']);
    await refreshDetail();
  }

  Future<void> refreshDetail() async {
    final id = currentBondId;
    if (id == 0) return;
    loading.value = true;
    try {
      final results = await Future.wait([
        _service.commitments(id),
        _service.account(id),
        _service.flows(id),
        _service.events(id),
        _service.redemptions(id),
      ]);
      commitments.value = List<dynamic>.from(results[0] as List);
      account.value = Map<String, dynamic>.from(results[1] as Map);
      flows.value = List<dynamic>.from(results[2] as List);
      events.value = List<dynamic>.from(results[3] as List);
      redemptions.value = List<dynamic>.from(results[4] as List);
      // 星星单独拉：它挂了不该把整页数据拖成空白
      try {
        stars.value = await _service.stars(id);
      } catch (_) {}
    } catch (_) {
    } finally {
      loading.value = false;
    }
  }

  /// 按手机号建立对等关系（伴侣 / 朋友）。bondType 只影响这段关系的语义，
  /// 不影响权限：两端地位相同，都能设定约定、奖励时间。
  Future<bool> bindByPhone(String phone, {String bondType = 'couple'}) async {
    try {
      final peer = await _service.requestLookup(phone);
      if (peer == null) return false;
      await _service.bind(
        bondType: bondType,
        subjectType: 'user',
        subjectId: peer['id'] is int ? peer['id'] : int.parse('${peer['id']}'),
      );
      await refreshBonds();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 同意待确认的关系。成功返回空串，失败返回提示。
  Future<String> acceptLink() async {
    try {
      await _service.acceptBond(currentBondId);
      await refreshBonds();
      return '';
    } catch (e) {
      return '确认失败，请下拉刷新后重试';
    }
  }

  /// 拒绝待确认的关系。
  Future<String> rejectLink() async {
    try {
      await _service.rejectBond(currentBondId);
      await refreshBonds();
      return '';
    } catch (e) {
      return '操作失败，请重试';
    }
  }

  /// 用本机已有的孩子档案建立家庭关系：孩子没有自己的手机号时走这条。
  Future<bool> bindChildProfile(int childId) async {
    try {
      await _service.bind(
        bondType: 'family',
        subjectType: 'child',
        subjectId: childId,
      );
      await refreshBonds();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 生成共同监督者邀请码；失败返回 null。
  Future<String?> createGuardianInvite() async {
    try {
      final data = await _service.inviteGuardian(currentBondId);
      return data['code']?.toString();
    } catch (_) {
      return null;
    }
  }

  /// 邀请孩子用自己的手机号账号加入，返回邀请码；失败返回 null。
  Future<String?> createChildInvite(String phone) async {
    try {
      final data = await _service.inviteChild(phone);
      return data['code']?.toString();
    } catch (_) {
      return null;
    }
  }

  /// 兑换邀请码；成功返回空串，失败返回可直接展示的提示。
  Future<String> joinByCode(String code) async {
    try {
      await _service.joinByCode(code);
      await refreshBonds();
      return '';
    } catch (e) {
      final text = '$e';
      if (text.contains('邀请码')) return '邀请码无效、已过期或已被使用';
      if (text.contains('监督者')) return '这条关系已经有两个大人了';
      return '加入失败，请检查邀请码';
    }
  }

  Future<bool> createCommitment(String title, Map<String, dynamic> rules,
      {int periodDays = 7, bool shareLocation = false,
      String mode = 'supervise'}) async {
    try {
      await _service.setCommitment(currentBondId,
          title: title, rules: rules, periodDays: periodDays,
          shareLocation: shareLocation, mode: mode);
      await refreshDetail();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 今天做到了：共同约定只点亮我这半边。
  Future<bool> checkIn(int commitmentId) async {
    try {
      await _service.checkCommitment(commitmentId);
      await refreshDetail();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 点错了，撤回今天的打卡。
  Future<bool> undoCheckIn(int commitmentId) async {
    try {
      await _service.uncheckCommitment(commitmentId);
      await refreshDetail();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 解除约定。共同约定第一次点只是「提出」，等对方点头才结束。
  Future<bool> requestEnd(int commitmentId) async {
    try {
      await _service.requestEndCommitment(commitmentId);
      await refreshDetail();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> cancelEnd(int commitmentId) async {
    try {
      await _service.cancelEndCommitment(commitmentId);
      await refreshDetail();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 结束这段约定（对等）/ 移除这台设备（家庭）。
  Future<bool> endBond() async {
    try {
      await _service.unbind(currentBondId);
      await refreshBonds();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 提前结算这一期。
  Future<bool> settle(int commitmentId) async {
    try {
      await _service.settleCommitment(commitmentId);
      await refreshDetail();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 续一期：内容照抄、重新确认、从今天起算。
  Future<bool> renew(int commitmentId, {int? periodDays}) async {
    try {
      await _service.renewCommitment(commitmentId, periodDays: periodDays);
      await refreshDetail();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 生成设备码；失败返回 null。
  Future<String?> createDeviceCode() async {
    try {
      final data = await _service.deviceCode(currentBondId);
      return data['code']?.toString();
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> deviceStatus() async {
    try {
      return await _service.deviceStatus(currentBondId);
    } catch (_) {
      return {};
    }
  }

  Future<List<dynamic>> journal() async {
    try {
      return await _service.journal(currentBondId);
    } catch (_) {
      return [];
    }
  }

  Future<bool> accept(int commitmentId) async {
    try {
      await _service.acceptCommitment(commitmentId);
      await refreshDetail();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 撤回一条自己定的约定。
  ///
  /// 写错了、或者对方一直没确认，发起方总得有个收回去的口子——
  /// 否则卡片就永远挂在那儿「待确认」，谁也没法动。
  Future<bool> endCommitment(int commitmentId) async {
    try {
      await _service.endCommitment(commitmentId);
      await refreshDetail();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> applyLocally(int commitmentId, Map<String, dynamic> rules) async {
    // 本人授权 + 本机生效，iOS 叙事成立的关键路径
    final granted = await _executor.authorizationStatus();
    if (granted != 'granted') {
      final ok = await _executor.requestAuthorization();
      if (!ok) return false;
    }
    final applied = await _executor.applyCommitment(commitmentId, jsonEncode(rules));
    if (applied) {
      await _service.reportEvent(currentBondId,
          eventType: 'grant', commitmentId: commitmentId,
          detail: {'platform': _executor.supported ? 'native' : 'mock'});
      await refreshDetail();
    }
    return applied;
  }

  Future<bool> revokeLocally(int commitmentId) async {
    final ok = await _executor.revokeCommitment(commitmentId);
    if (ok) {
      await _service.reportEvent(currentBondId,
          eventType: 'revoke', commitmentId: commitmentId);
      await refreshDetail();
    }
    return ok;
  }

  /// 身份类异常：登出/重新登录立即上报，监督方可追溯。
  Future<void> reportAuthEvent(String eventType) async {
    if (currentBondId == 0) return;
    await _service.reportEvent(currentBondId, eventType: eventType);
  }

  Future<bool> grant(int minutes, {String? description}) async {
    try {
      await _service.grant(currentBondId,
          subjectType: subjectType, subjectId: subjectId,
          minutes: minutes, description: description);
      await refreshDetail();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> redeem(int minutes, String rewardType, Map<String, dynamic> reward) async {
    try {
      await _service.redeem(currentBondId,
          subjectType: subjectType, subjectId: subjectId,
          minutes: minutes, rewardType: rewardType, reward: reward);
      await refreshDetail();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> review(int redemptionId, bool approve) async {
    try {
      await _service.reviewRedemption(redemptionId, approve: approve);
      await refreshDetail();
      return true;
    } catch (_) {
      return false;
    }
  }

  int get balance => account['balance'] is int
      ? account['balance']
      : int.tryParse('${account['balance'] ?? 0}') ?? 0;
}
