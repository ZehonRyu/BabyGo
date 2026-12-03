import 'dart:async';

import 'package:get/get.dart';
import 'package:dio/dio.dart';
import 'package:babygo_front/utils/storage_util.dart';
import 'package:babygo_front/config/app_config.dart';

class ApiService extends GetxService {
  late Dio _dio;
  final StorageUtil _storage = StorageUtil();
  Completer<bool>? _refreshCompleter;

  String get baseUrl => AppConfig.apiBaseUrl;

  @override
  void onInit() {
    super.onInit();
    print('ApiService baseUrl = $baseUrl');
    _dio = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(milliseconds: 15000),
      receiveTimeout: const Duration(milliseconds: 20000),
    ));
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        // 设置页可改 API，动态覆盖
        options.baseUrl = baseUrl;
        if (!_isAuthFree(options.path)) {
          await _ensureFreshToken();
        }
        final token = _storage.getToken();
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        if (error.response?.statusCode == 401 && !_isAuthFree(error.requestOptions.path)) {
          final refreshed = await _tryRefresh();
          if (refreshed) {
            try {
              final req = error.requestOptions;
              req.baseUrl = baseUrl;
              req.headers['Authorization'] = 'Bearer ${_storage.getToken()}';
              final clone = await _dio.fetch(req);
              return handler.resolve(clone);
            } catch (_) {
              _forceLogout();
              return handler.next(error);
            }
          }
          _forceLogout();
        }
        handler.next(error);
      },
    ));
  }

  bool _isAuthFree(String path) {
    return path.contains('/user/login') ||
        path.contains('/user/register') ||
        path.contains('/user/refresh') ||
        path.contains('/app/version');
  }

  Future<void> _ensureFreshToken() async {
    final expiresAt = _storage.getTokenExpiresAt();
    if (expiresAt == null) return;
    final remain = expiresAt - DateTime.now().millisecondsSinceEpoch;
    // 提前 2 分钟刷新，避免边界 401
    if (remain < 2 * 60 * 1000) {
      await _tryRefresh();
    }
  }

  Future<bool> _tryRefresh() async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }
    final refresh = _storage.getRefreshToken();
    if (refresh == null || refresh.isEmpty) return false;

    _refreshCompleter = Completer<bool>();
    try {
      final bare = Dio(BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(milliseconds: 10000),
      ));
      final response = await bare.post('/user/refresh', data: {'refresh_token': refresh});
      final data = _asMap(response.data);
      final access = data['access_token']?.toString() ?? '';
      if (access.isEmpty) {
        _refreshCompleter!.complete(false);
        return false;
      }
      saveAuthTokens(data);
      _refreshCompleter!.complete(true);
      return true;
    } catch (e) {
      print('Token refresh failed: $e');
      _refreshCompleter!.complete(false);
      return false;
    } finally {
      _refreshCompleter = null;
    }
  }

  void saveAuthTokens(Map<String, dynamic> data) {
    final access = data['access_token']?.toString() ?? '';
    final refresh = data['refresh_token']?.toString();
    final expiresIn = data['expires_in'] is num
        ? (data['expires_in'] as num).toInt()
        : 7200;
    if (access.isNotEmpty) _storage.saveToken(access);
    if (refresh != null && refresh.isNotEmpty) _storage.saveRefreshToken(refresh);
    _storage.saveTokenExpiresAt(
      DateTime.now().millisecondsSinceEpoch + expiresIn * 1000,
    );
  }

  void _forceLogout() {
    _storage.clearSession();
    if (Get.currentRoute != '/login') {
      Get.offAllNamed('/login');
    }
  }

  Future<Map<String, dynamic>> login(String phone, String password) async {
    final response = await _dio.post('/user/login', data: {
      'phone': phone,
      'password': password,
    });
    final data = _asMap(response.data);
    saveAuthTokens(data);
    return data;
  }

  Future<Map<String, dynamic>> register(String phone, String password, String nickname) async {
    final response = await _dio.post('/user/register', data: {
      'phone': phone,
      'password': password,
      'nickname': nickname,
    });
    final data = _asMap(response.data);
    saveAuthTokens(data);
    return data;
  }

  Future<bool> verifyPassword(String password) async {
    final response = await _dio.post('/user/verify-password', data: {
      'password': password,
    });
    final data = _asMap(response.data);
    return data['ok'] == true;
  }

  Future<Map<String, dynamic>> getAppVersion() async {
    final response = await _dio.get('/app/version');
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> getUserInfo() async {
    final response = await _dio.get('/user/me');
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> updateUserInfo(Map<String, dynamic> data) async {
    final response = await _dio.put('/user/me', data: data);
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> enterKidSession(int childId) async {
    final response = await _dio.post('/user/enter-kid-session', data: {
      'child_id': childId,
    });
    final data = _asMap(response.data);
    saveAuthTokens(data);
    return data;
  }

  Future<Map<String, dynamic>> exitKidSession(String password) async {
    final response = await _dio.post('/user/exit-kid-session', data: {
      'password': password,
    });
    final data = _asMap(response.data);
    saveAuthTokens(data);
    return data;
  }

  Future<void> deleteAccount(String password) async {
    await _dio.post('/user/me/delete', data: {
      'password': password,
    });
  }

  Future<Map<String, dynamic>> uploadImage(String filePath) async {
    final name = filePath.split('/').last;
    final form = FormData.fromMap({
      'file': await MultipartFile.fromFile(filePath, filename: name),
    });
    final response = await _dio.post(
      '/upload/image',
      data: form,
      options: Options(
        receiveTimeout: const Duration(seconds: 45),
        sendTimeout: const Duration(seconds: 45),
      ),
    );
    return _asMap(response.data);
  }

  Future<List<dynamic>> getChildren() async {
    final response = await _dio.get('/child');
    return response.data is List ? response.data : [];
  }

  Future<Map<String, dynamic>> createChild(Map<String, dynamic> data) async {
    final response = await _dio.post('/child', data: data);
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> updateChild(int id, Map<String, dynamic> data) async {
    final response = await _dio.put('/child/$id', data: data);
    return _asMap(response.data);
  }

  Future<void> deleteChild(int id) async {
    await _dio.delete('/child/$id');
  }

  Future<List<dynamic>> getTasks(int? childId) async {
    final response = await _dio.get('/task', queryParameters: childId != null ? {'child_id': childId} : null);
    return response.data is List ? response.data : [];
  }

  Future<Map<String, dynamic>> createTask(Map<String, dynamic> data) async {
    final response = await _dio.post('/task', data: data);
    return _asMap(response.data);
  }

  Future<void> deleteTask(int id) async {
    await _dio.delete('/task/$id');
  }

  Future<List<dynamic>> getCheckRecords(int childId) async {
    final response = await _dio.get('/task/check/list', queryParameters: {'child_id': childId});
    return response.data is List ? response.data : [];
  }

  Future<Map<String, dynamic>> createCheckRecord(Map<String, dynamic> data) async {
    final response = await _dio.post('/task/check', data: data);
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> getTodayCheckStats(int childId) async {
    final response = await _dio.get('/task/check/today-stats', queryParameters: {'child_id': childId});
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> getWeekCheckStats(int childId) async {
    final response = await _dio.get('/task/check/week-stats', queryParameters: {'child_id': childId});
    return _asMap(response.data);
  }

  Future<List<dynamic>> getCheckRewardConfigs() async {
    final response = await _dio.get('/task/check/reward-config');
    return response.data is List ? response.data : [];
  }

  Future<Map<String, dynamic>> updateCheckRewardConfig(int configId, Map<String, dynamic> data) async {
    final response = await _dio.put('/task/check/reward-config/$configId', data: data);
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> startTomato(int childId, int? taskId, int durationMinutes, String deviceType) async {
    final data = <String, dynamic>{
      'child_id': childId,
      'plan_duration_minutes': durationMinutes,
      'device_type': deviceType,
    };
    if (taskId != null && taskId > 0) {
      data['task_id'] = taskId;
    }
    final response = await _dio.post('/tomato', data: data);
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> getTomatoStatus(int childId) async {
    final response = await _dio.get('/tomato/status', queryParameters: {'child_id': childId});
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> stopTomato(int tomatoId, int status) async {
    final response = await _dio.put('/tomato/$tomatoId/stop', queryParameters: {'status': status});
    return _asMap(response.data);
  }

  Future<void> remoteStopTomato(int tomatoId) async {
    await _dio.post('/tomato/remote/stop', data: {'tomato_id': tomatoId});
  }

  Future<List<dynamic>> getRewardConfigs() async {
    final response = await _dio.get('/reward/config');
    return response.data is List ? response.data : [];
  }

  Future<Map<String, dynamic>> createReward(Map<String, dynamic> data) async {
    final response = await _dio.post('/reward/config', data: data);
    return _asMap(response.data);
  }

  Future<void> deleteReward(int id) async {
    await _dio.delete('/reward/config/$id');
  }

  Future<List<dynamic>> getExchanges(int? status) async {
    final response = await _dio.get('/reward/exchange/list', queryParameters: status != null ? {'status': status} : null);
    return response.data is List ? response.data : [];
  }

  Future<Map<String, dynamic>> createExchange(int childId, int rewardId) async {
    final response = await _dio.post('/reward/exchange', data: {
      'child_id': childId,
      'reward_id': rewardId,
    });
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> approveExchange(int exchangeId, int status, String remark) async {
    final response = await _dio.put('/reward/exchange/$exchangeId', data: {
      'status': status,
      'remark': remark,
    });
    return _asMap(response.data);
  }

  Future<List<dynamic>> getScoreFlows(int childId) async {
    final response = await _dio.get('/reward/score/flow', queryParameters: {'child_id': childId});
    return response.data is List ? response.data : [];
  }

  Future<List<dynamic>> getPromises(int? childId) async {
    final response = await _dio.get('/promise', queryParameters: childId != null ? {'child_id': childId} : null);
    return response.data is List ? response.data : [];
  }

  Future<Map<String, dynamic>> createPromise(Map<String, dynamic> data) async {
    final response = await _dio.post('/promise', data: data);
    return _asMap(response.data);
  }

  Future<void> deletePromise(int id) async {
    await _dio.delete('/promise/$id');
  }

  Future<Map<String, dynamic>> getHabitSetting(int childId) async {
    final response = await _dio.get('/habit/child/$childId');
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> updateHabitSetting(int childId, Map<String, dynamic> data) async {
    final response = await _dio.put('/habit/child/$childId', data: data);
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> getTodayPlan(int childId) async {
    final response = await _dio.get('/habit/child/$childId/today-plan');
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> getHomeSummary() async {
    final response = await _dio.get('/family/home-summary');
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> getTodaySupervise() async {
    final response = await _dio.get('/family/today-supervise');
    return _asMap(response.data);
  }

  Future<List<dynamic>> getPendingChecks({int? childId}) async {
    final response = await _dio.get(
      '/family/pending-checks',
      queryParameters: childId != null ? {'child_id': childId} : null,
    );
    return response.data is List ? response.data : [];
  }

  Future<Map<String, dynamic>> reviewCheck(int recordId, String action, {String? comment, double? scoreOverride}) async {
    final data = <String, dynamic>{'action': action};
    if (comment != null) data['comment'] = comment;
    if (scoreOverride != null) data['score_override'] = scoreOverride;
    final response = await _dio.post('/family/check/$recordId/review', data: data);
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> adjustScore(int childId, double delta, String reason) async {
    final response = await _dio.post('/family/score-adjust', data: {
      'child_id': childId,
      'delta': delta,
      'reason': reason,
    });
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> acceptPromise(int promiseId) async {
    final response = await _dio.post('/promise/$promiseId/accept');
    return _asMap(response.data);
  }

  /// 语音助手：一句话 -> 结构化意图（后端调用大模型，前端不持有 key）
  Future<Map<String, dynamic>> assistantParse(
    String text, {
    int? childId,
    String role = 'parent',
  }) async {
    final response = await _dio.post(
      '/assistant/parse',
      data: {
        'text': text,
        if (childId != null) 'child_id': childId,
        'role': role,
      },
      options: Options(
        receiveTimeout: const Duration(seconds: 35),
        sendTimeout: const Duration(seconds: 10),
      ),
    );
    return _asMap(response.data);
  }

  Future<List<dynamic>> assistantSuggestions({
    int? childId,
    String role = 'parent',
  }) async {
    final data = await assistantSuggestionsRaw(childId: childId, role: role);
    final items = data['items'];
    return items is List ? items : [];
  }

  /// 建议列表 + 记忆提示（上次说过什么）。
  Future<Map<String, dynamic>> assistantSuggestionsRaw({
    int? childId,
    String role = 'parent',
  }) async {
    final response = await _dio.get('/assistant/suggestions', queryParameters: {
      if (childId != null) 'child_id': childId,
      'role': role,
    });
    return _asMap(response.data);
  }

  /// 执行完回写一句，供「再来一次」复用。
  Future<void> assistantRemember(String summary) async {
    try {
      await _dio.post('/assistant/remember', data: {
        'summary': summary,
        'applied': true,
      });
    } catch (_) {
      // 记忆失败不影响主流程
    }
  }

  /// 纠正说法：让「阅读」以后就等于「练钢琴」。
  Future<void> assistantLearn(String phrase, String target) async {
    try {
      await _dio.post('/assistant/learn', data: {
        'phrase': phrase,
        'target': target,
      });
    } catch (_) {}
  }

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return <String, dynamic>{};
  }
}
