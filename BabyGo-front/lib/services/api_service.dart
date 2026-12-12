import 'dart:async';

import 'package:get/get.dart' hide FormData, MultipartFile;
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
        final revoked = _sessionRevokedMessage(error);
        if (revoked != null) {
          // 被其它设备挤下线：刷新令牌同样无效，直接回登录页并说明原因
          _forceLogout(message: revoked);
          return handler.next(error);
        }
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
              _forceLogout(message: '登录已过期，请重新登录');
              return handler.next(error);
            }
          }
          _forceLogout(message: '登录已过期，请重新登录');
        }
        handler.next(error);
      },
    ));
  }

  bool _isAuthFree(String path) {
    return path.contains('/user/login') ||
        path.contains('/user/register') ||
        path.contains('/user/sms-code') ||
        path.contains('/user/refresh') ||
        path.contains('/app/version');
  }

  /// 把后端返回的错误转成一句可以直接展示的话。
  /// FastAPI 的 detail 可能是字符串，也可能是 {code, message} 结构。
  static String? serverMessage(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final detail = data['detail'];
        if (detail is String && detail.isNotEmpty) return detail;
        if (detail is Map && detail['message'] != null) {
          return detail['message'].toString();
        }
      }
      final type = error.type;
      if (type == DioExceptionType.connectionTimeout ||
          type == DioExceptionType.receiveTimeout ||
          type == DioExceptionType.sendTimeout) {
        return '连接服务器超时，请检查网络或服务器地址';
      }
      if (type == DioExceptionType.connectionError) {
        return '连不上服务器，请检查网络或服务器地址';
      }
      return null;
    }
    return null;
  }

  /// 识别后端返回的「被挤下线」标识，普通未登录/过期返回 null。
  String? _sessionRevokedMessage(DioException error) {
    if (error.response?.statusCode != 401) return null;
    final data = error.response?.data;
    if (data is Map) {
      final detail = data['detail'];
      if (detail is Map && detail['code'] == 'session_revoked') {
        return detail['message']?.toString() ?? '账号已在其他设备登录，当前设备已退出';
      }
    }
    return null;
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

  static int _lastLogoutNoticeAt = 0;

  void _forceLogout({String? message}) {
    _storage.clearSession();
    if (Get.currentRoute != '/login') {
      Get.offAllNamed('/login');
    }
    if (message == null || message.isEmpty) return;
    // 多个并发请求同时 401 时只提示一次
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastLogoutNoticeAt < 3000) return;
    _lastLogoutNoticeAt = now;
    Future.delayed(const Duration(milliseconds: 400), () {
      try {
        Get.snackbar(
          '需要重新登录',
          message,
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 4),
        );
      } catch (_) {}
    });
  }

  /// 注销服务端会话。用裸 Dio 并显式带令牌，避免走拦截器时本地已清 token
  /// 而被误判成「登录已过期」，也避免失败时再触发一次强制登出。
  Future<void> logoutServer({String? token}) async {
    final raw = token ?? _storage.getToken();
    if (raw == null || raw.isEmpty) return;
    try {
      final bare = Dio(BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 5),
      ));
      await bare.post(
        '/user/logout',
        options: Options(headers: {'Authorization': 'Bearer $raw'}),
      );
    } catch (_) {
      // 网络不可达或会话已失效都无需处理
    }
  }

  /// 获取短信验证码。开发模式后端会回传 dev_code（默认 123456）。
  Future<Map<String, dynamic>> sendSmsCode(
    String phone, {
    String purpose = 'login',
  }) async {
    final response = await _dio.post('/user/sms-code', data: {
      'phone': phone,
      'purpose': purpose,
    });
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> login(String phone, String password, String code) async {
    final response = await _dio.post('/user/login', data: {
      'phone': phone,
      'password': password,
      'code': code,
    });
    final data = _asMap(response.data);
    saveAuthTokens(data);
    return data;
  }

  Future<Map<String, dynamic>> register(
      String phone, String password, String nickname, String code) async {
    final response = await _dio.post('/user/register', data: {
      'phone': phone,
      'password': password,
      'nickname': nickname,
      'code': code,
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

  /// 通用请求：供新模块（自律关系等）复用同一套 token/刷新/动态地址逻辑。
  Future<Map<String, dynamic>> requestGet(String path, {Map<String, dynamic>? query}) async {
    final response = await _dio.get(path, queryParameters: query);
    return _asMap(response.data);
  }

  Future<List<dynamic>> requestGetList(String path, {Map<String, dynamic>? query}) async {
    final response = await _dio.get(path, queryParameters: query);
    final data = response.data;
    return data is List ? List<dynamic>.from(data) : <dynamic>[];
  }

  Future<Map<String, dynamic>> requestPost(String path, {dynamic data}) async {
    final response = await _dio.post(path, data: data);
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> requestPut(String path, {dynamic data}) async {
    final response = await _dio.put(path, data: data);
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> requestDelete(String path) async {
    final response = await _dio.delete(path);
    return _asMap(response.data);
  }

  /// 设备心跳：让服务端知道本机仍在线，用于推断「疑似卸载/长期离线」。
  Future<Map<String, dynamic>> deviceHeartbeat() async {
    final response = await _dio.post('/device/heartbeat');
    return _asMap(response.data);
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

  /// 打卡记录：subject 为空时按孩子，否则按统一主体（自己/搭档/孩子）。
  Future<List<dynamic>> getCheckRecords(int childId, {Map<String, dynamic>? subject}) async {
    final query = subject ?? {'child_id': childId};
    final response = await _dio.get('/task/check/list', queryParameters: query);
    return response.data is List ? response.data : [];
  }

  Future<Map<String, dynamic>> createCheckRecord(Map<String, dynamic> data) async {
    final response = await _dio.post('/task/check', data: data);
    return _asMap(response.data);
  }

  /// 证据打卡：照片/自拍 + 一句话，交给 AI 对照承诺判定。
  Future<Map<String, dynamic>> submitEvidence(Map<String, dynamic> data) async {
    final response = await _dio.post('/evidence/check', data: data);
    return _asMap(response.data);
  }

  /// 监督者待审的证据列表。
  Future<List<dynamic>> getPendingEvidence() async {
    final response = await _dio.get('/evidence/pending');
    return response.data is List ? List<dynamic>.from(response.data) : <dynamic>[];
  }

  Future<Map<String, dynamic>> reviewEvidence(
    int recordId,
    String action, {
    String? comment,
    double? scoreOverride,
  }) async {
    final response = await _dio.post('/evidence/$recordId/review', data: {
      'action': action,
      if (comment != null) 'comment': comment,
      if (scoreOverride != null) 'score_override': scoreOverride,
    });
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> setEvidenceAutoReward(
    String targetType,
    int targetId,
    bool enabled,
  ) async {
    final response = await _dio.put('/evidence/auto-reward', data: {
      'target_type': targetType,
      'target_id': targetId,
      'enabled': enabled,
    });
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> getTodayCheckStats(int childId, {Map<String, dynamic>? subject}) async {
    final response = await _dio.get('/task/check/today-stats',
        queryParameters: subject ?? {'child_id': childId});
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> getWeekCheckStats(int childId, {Map<String, dynamic>? subject}) async {
    final response = await _dio.get('/task/check/week-stats',
        queryParameters: subject ?? {'child_id': childId});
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

  Future<Map<String, dynamic>> startTomato(int childId, int? taskId, int durationMinutes, String deviceType,
      {Map<String, dynamic>? subject}) async {
    final data = <String, dynamic>{
      if (subject == null) 'child_id': childId,
      if (subject != null) ...subject,
      'plan_duration_minutes': durationMinutes,
      'device_type': deviceType,
    };
    if (taskId != null && taskId > 0) {
      data['task_id'] = taskId;
    }
    final response = await _dio.post('/tomato', data: data);
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> getTomatoStatus(int childId, {Map<String, dynamic>? subject}) async {
    final response = await _dio.get('/tomato/status',
        queryParameters: subject ?? {'child_id': childId});
    return _asMap(response.data);
  }

  Future<Map<String, dynamic>> stopTomato(int tomatoId, int status) async {
    final response = await _dio.put('/tomato/$tomatoId/stop', queryParameters: {'status': status});
    return _asMap(response.data);
  }

  Future<void> remoteStopTomato(int tomatoId) async {
    await _dio.post('/tomato/remote/stop', data: {'tomato_id': tomatoId});
  }

  /// 专注看板：默认问「我自己」的数据，days 控制看板区间。
  Future<Map<String, dynamic>> getTomatoSummary({int days = 7}) async {
    final response =
        await _dio.get('/tomato/summary', queryParameters: {'days': days});
    return _asMap(response.data);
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

  /// 小星聊天：多轮对话，顺带出一个目标草案（不写库）。
  Future<Map<String, dynamic>> assistantChat({
    required List<Map<String, String>> messages,
    String? subjectType,
    int? subjectId,
    Map<String, dynamic>? current,
  }) async {
    final response = await _dio.post(
      '/assistant/chat',
      data: {
        'messages': messages,
        if (subjectType != null) 'subject_type': subjectType,
        if (subjectId != null) 'subject_id': subjectId,
        if (current != null) 'current': current,
      },
      options: Options(
        receiveTimeout: const Duration(seconds: 45),
        sendTimeout: const Duration(seconds: 10),
      ),
    );
    return _asMap(response.data);
  }

  /// AI 自检：只回答模型通不通，不写任何东西。
  Future<Map<String, dynamic>> assistantPing() async {
    final response = await _dio.get(
      '/assistant/ping',
      options: Options(receiveTimeout: const Duration(seconds: 30)),
    );
    return _asMap(response.data);
  }

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return <String, dynamic>{};
  }
}
