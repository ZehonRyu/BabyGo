import 'package:get/get.dart';
import 'package:babygo_front/services/api_service.dart';

/// AI 教练接口。教练挂在账号上，不属于任何一条关系。
class CoachService {
  final ApiService _api = Get.find();

  Future<Map<String, dynamic>> profile() => _api.requestGet('/coach/profile');

  /// DIY 教练：一个人可以有几位，各管各的目标。
  Future<List<dynamic>> personas() => _api.requestGetList('/coach/personas');

  Future<Map<String, dynamic>> createPersona(Map<String, dynamic> data) =>
      _api.requestPost('/coach/personas', data: data);

  Future<Map<String, dynamic>> updatePersona(int id, Map<String, dynamic> data) =>
      _api.requestPut('/coach/personas/$id', data: data);

  Future<void> deletePersona(int id) => _api.requestDelete('/coach/personas/$id');

  Future<List<dynamic>> goals(int personaId) =>
      _api.requestGetList('/coach/personas/$personaId/goals');

  Future<Map<String, dynamic>> createGoal(int personaId, Map<String, dynamic> data) =>
      _api.requestPost('/coach/personas/$personaId/goals', data: data);

  Future<Map<String, dynamic>> personaPlan(int personaId, String title) =>
      _api.requestPost('/coach/personas/$personaId/plan', data: {'title': title});

  Future<Map<String, dynamic>> nudge(int personaId) =>
      _api.requestGet('/coach/personas/$personaId/nudge');

  Future<Map<String, dynamic>> addPlan(String title) =>
      _api.requestPost('/coach/plan', data: {'title': title});

  Future<Map<String, dynamic>> togglePlan(int id) =>
      _api.requestPost('/coach/plan/$id/done');

  Future<Map<String, dynamic>> chat(String message) =>
      _api.requestPost('/coach/chat', data: {'message': message});

  /// 跟指定教练说：它的风格和目标会带进对话上下文。
  Future<Map<String, dynamic>> chatWithPersona(int personaId, String message) =>
      _api.requestPost('/coach/chat', data: {
        'message': message,
        'persona_id': personaId,
      });

  Future<Map<String, dynamic>> requestRedeem(int minutes, {String? reward}) =>
      _api.requestPost('/coach/redeem', data: {
        'minutes': minutes,
        if (reward != null) 'reward': reward,
      });

  Future<Map<String, dynamic>> confirmRedeem(int id) =>
      _api.requestPost('/coach/redeem/$id/confirm');

  Future<void> cancelRedeem(int id) => _api.requestDelete('/coach/redeem/$id');
}
