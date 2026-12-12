import 'package:get/get.dart';
import 'package:babygo_front/services/api_service.dart';

/// 目标：全系统唯一的一层。对话出草案，确认才落库，进度从这里回读。
/// 老的 /coach/personas/{id}/goals 只有一句文本，没有执行体，已不在这里用。
class GoalService {
  final ApiService _api = Get.find();

  /// 说一句话拿草案。不写库；mode=question 表示教练还要问一句。
  Future<Map<String, dynamic>> draft(
    String text, {
    String? subjectType,
    int? subjectId,
    int? personaId,
    int round = 1,
    List<String>? history,
  }) =>
      _api.requestPost('/goal/draft', data: {
        'text': text,
        'round': round,
        if (subjectType != null) 'subject_type': subjectType,
        if (subjectId != null) 'subject_id': subjectId,
        if (personaId != null) 'persona_id': personaId,
        if (history != null && history.isNotEmpty) 'history': history,
      });

  /// 用户点了「就按这个来」才真正建目标 + 今天那件事。
  Future<Map<String, dynamic>> commit(Map<String, dynamic> draft) =>
      _api.requestPost('/goal/commit', data: draft);

  Future<Map<String, dynamic>> list({String? subjectType, int? subjectId}) =>
      _api.requestGet('/goal/list', query: {
        if (subjectType != null) 'subject_type': subjectType,
        if (subjectId != null) 'subject_id': subjectId,
      });

  /// 首页用：正在进行的、今天还差什么。
  Future<Map<String, dynamic>> today({String? subjectType, int? subjectId}) =>
      _api.requestGet('/goal/today', query: {
        if (subjectType != null) 'subject_type': subjectType,
        if (subjectId != null) 'subject_id': subjectId,
      });

  Future<Map<String, dynamic>> confirm(int id) => _api.requestPost('/goal/$id/confirm');

  Future<Map<String, dynamic>> reject(int id) => _api.requestPost('/goal/$id/reject');

  Future<Map<String, dynamic>> end(int id) => _api.requestPost('/goal/$id/end');

  Future<Map<String, dynamic>> review(int id) => _api.requestPost('/goal/$id/review');

  /// 监督者按目标授权 AI 自动发星（时间币不在此列）。
  Future<Map<String, dynamic>> setAutoReward(int id, bool enabled) =>
      _api.requestPut('/evidence/auto-reward', data: {
        'target_type': 'goal',
        'target_id': id,
        'enabled': enabled,
      });
}
