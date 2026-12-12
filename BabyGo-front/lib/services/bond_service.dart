import 'dart:convert';

import 'package:get/get.dart';
import 'package:babygo_front/services/api_service.dart';

/// 自律关系 API 封装。所有路径对应后端 /api/bond。
class BondService {
  final ApiService _api = Get.find();

  Future<List<dynamic>> myBonds() => _api.requestGetList('/bond/mine');

  /// 按手机号查找可绑定的用户，返回 {id, nickname}；未找到返回 null。
  Future<Map<String, dynamic>?> requestLookup(String phone) async {
    try {
      final data = await _api.requestPost('/user/lookup', data: {'phone': phone});
      if (data.isEmpty) return null;
      return data;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> bind({
    required String bondType,
    required String subjectType,
    required int subjectId,
  }) =>
      _api.requestPost('/bond', data: {
        'bond_type': bondType,
        'subject_type': subjectType,
        'subject_id': subjectId,
      });

  Future<void> unbind(int bondId) => _api.requestDelete('/bond/$bondId');

  /// 同意一段待确认的关系。对等关系必须对方点头才生效。
  Future<Map<String, dynamic>> acceptBond(int bondId) =>
      _api.requestPost('/bond/$bondId/accept');

  /// 拒绝一段待确认的关系，双方列表里都不再出现。
  Future<Map<String, dynamic>> rejectBond(int bondId) =>
      _api.requestPost('/bond/$bondId/reject');

  /// 生成共同监督者邀请码（家庭关系里邀请第二位监督者）。
  Future<Map<String, dynamic>> inviteGuardian(int bondId) =>
      _api.requestPost('/bond/$bondId/invite');

  /// 生成孩子账号邀请码：孩子有自己的手机号时，由孩子本人确认后建立关系。
  Future<Map<String, dynamic>> inviteChild(String phone) =>
      _api.requestPost('/bond/invite-child', data: {'phone': phone});

  /// 兑换邀请码：成为共同监督者，或作为被监督方加入家庭关系。
  Future<Map<String, dynamic>> joinByCode(String code) =>
      _api.requestPost('/bond/join', data: {'code': code});

  Future<List<dynamic>> commitments(int bondId) =>
      _api.requestGetList('/bond/$bondId/commitments');

  Future<Map<String, dynamic>> setCommitment(
    int bondId, {
    required String title,
    required Map<String, dynamic> rules,
    DateTime? startAt,
    DateTime? endAt,
    int? periodDays,
    bool shareLocation = false,
    String mode = 'supervise',
  }) =>
      _api.requestPost('/bond/$bondId/commitment', data: {
        'title': title,
        'rules_json': _json(rules),
        if (startAt != null) 'start_at': startAt.toIso8601String(),
        if (endAt != null) 'end_at': endAt.toIso8601String(),
        if (periodDays != null) 'period_days': periodDays,
        'share_location': shareLocation,
        'mode': mode,
      });

  Future<Map<String, dynamic>> acceptCommitment(int commitmentId) =>
      _api.requestPost('/bond/commitment/$commitmentId/accept');

  Future<Map<String, dynamic>> endCommitment(int commitmentId) =>
      _api.requestPost('/bond/commitment/$commitmentId/end');

  /// 今天这件事我做到了。共同约定只点亮我这半边。
  Future<Map<String, dynamic>> checkCommitment(int commitmentId) =>
      _api.requestPost('/bond/commitment/$commitmentId/check');

  /// 点错了撤销今天的打卡（星星和事件一起退回）。
  Future<Map<String, dynamic>> uncheckCommitment(int commitmentId) =>
      _api.requestDelete('/bond/commitment/$commitmentId/check');

  /// 解除约定：共同约定要提一次、对方点一次，单人约定一次就结束。
  Future<Map<String, dynamic>> requestEndCommitment(int commitmentId) =>
      _api.requestPost('/bond/commitment/$commitmentId/end-request');

  Future<Map<String, dynamic>> cancelEndCommitment(int commitmentId) =>
      _api.requestPost('/bond/commitment/$commitmentId/end-cancel');

  /// 两个人各自的星星。
  Future<Map<String, dynamic>> stars(int bondId) =>
      _api.requestGet('/bond/$bondId/stars');

  /// 提前结算这一期。到期会自动结算，这里给「这期跑完了」留个手动口。
  Future<Map<String, dynamic>> settleCommitment(int commitmentId) =>
      _api.requestPost('/bond/commitment/$commitmentId/settle');

  /// 续一期：内容照抄、重新确认、从今天起算。断签不算失败。
  Future<Map<String, dynamic>> renewCommitment(int commitmentId, {int? periodDays}) =>
      _api.requestPost('/bond/commitment/$commitmentId/renew',
          data: {if (periodDays != null) 'period_days': periodDays});

  /// 记录册：一条关系一本，一期一页，自动生成。
  Future<List<dynamic>> journal(int bondId) =>
      _api.requestGetList('/bond/$bondId/journal');

  Future<Map<String, dynamic>> journalNote(int journalId, String note) =>
      _api.requestPost('/bond/journal/$journalId/note', data: {'note': note});

  /// 生成 6 位设备码：孩子手机上输入即可进入小孩视图，不需要孩子有账号。
  Future<Map<String, dynamic>> deviceCode(int bondId) =>
      _api.requestPost('/bond/$bondId/device-code');

  /// 孩子设备状态：多久没连上、最后在哪。只给事实。
  Future<Map<String, dynamic>> deviceStatus(int bondId) =>
      _api.requestGet('/bond/$bondId/device');

  Future<void> deviceHeartbeat(int bondId, {double? lat, double? lng, String? text}) =>
      _api.requestPost('/bond/$bondId/device/heartbeat', data: {
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
        if (text != null) 'text': text,
      });

  /// 孩子手机用设备码激活，直接进小孩视图。
  Future<Map<String, dynamic>> activateDevice(String code) =>
      _api.requestPost('/user/activate-device', data: {'code': code});

  Future<Map<String, dynamic>> account(int bondId) =>
      _api.requestGet('/bond/$bondId/credit');

  Future<List<dynamic>> flows(int bondId) =>
      _api.requestGetList('/bond/$bondId/credit/flows');

  Future<Map<String, dynamic>> grant(
    int bondId, {
    required String subjectType,
    required int subjectId,
    required int minutes,
    String? description,
  }) =>
      _api.requestPost('/bond/$bondId/credit/grant', data: {
        'subject_type': subjectType,
        'subject_id': subjectId,
        'minutes': minutes,
        if (description != null) 'description': description,
      });

  Future<List<dynamic>> events(int bondId) =>
      _api.requestGetList('/bond/$bondId/events');

  /// 上报本机状态证据；失败静默，不影响主流程。
  Future<void> reportEvent(
    int bondId, {
    required String eventType,
    int? commitmentId,
    Map<String, dynamic>? detail,
  }) async {
    try {
      await _api.requestPost('/bond/$bondId/event', data: {
        'event_type': eventType,
        if (commitmentId != null) 'commitment_id': commitmentId,
        'detail_json': _json(detail ?? {}),
      });
    } catch (_) {}
  }

  Future<List<dynamic>> redemptions(int bondId) =>
      _api.requestGetList('/bond/$bondId/redemptions');

  Future<Map<String, dynamic>> redeem(
    int bondId, {
    required String subjectType,
    required int subjectId,
    required int minutes,
    required String rewardType,
    Map<String, dynamic>? reward,
  }) =>
      _api.requestPost('/bond/$bondId/redeem', data: {
        'subject_type': subjectType,
        'subject_id': subjectId,
        'credit_amount': minutes,
        'reward_type': rewardType,
        'reward_json': _json(reward ?? {}),
      });

  Future<Map<String, dynamic>> reviewRedemption(
    int redemptionId, {
    required bool approve,
    String? remark,
  }) =>
      _api.requestPost('/bond/redeem/$redemptionId/review', data: {
        'approve': approve,
        if (remark != null) 'remark': remark,
      });

  String _json(Map<String, dynamic> value) => jsonEncode(value);
}
