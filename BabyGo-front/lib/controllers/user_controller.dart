import 'package:get/get.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/services/push_service.dart';
import 'package:babygo_front/utils/storage_util.dart';

class UserController extends GetxController {
  final ApiService _apiService = Get.find();
  final StorageUtil _storage = StorageUtil();
  
  RxString token = ''.obs;
  RxMap<String, dynamic> user = RxMap<String, dynamic>({});
  RxBool isLoggedIn = false.obs;
  RxString role = ''.obs;
  /// 最近一次登录/注册失败的原因，供登录页直接展示服务端文案
  String? lastError;

  @override
  void onInit() {
    super.onInit();
    token.value = _storage.getToken() ?? '';
    role.value = _storage.getRole() ?? '';
    final saved = _storage.getUser();
    if (saved != null) {
      user.assignAll(saved);
    }
    if (token.value.isNotEmpty) {
      isLoggedIn.value = true;
    }
  }

  Future<bool> login(String phone, String password, String code) async {
    lastError = null;
    try {
      final response = await _apiService.login(phone, password, code);
      final access = response['access_token']?.toString() ?? '';
      if (access.isEmpty) return false;
      token.value = access;
      _applyAuthPayload(response);
      isLoggedIn.value = true;
      PushService().start();
      PushService().reportIdentityEvent('login');
      return true;
    } catch (e) {
      print('Login error: $e');
      lastError = ApiService.serverMessage(e) ?? '登录失败，请稍后再试';
      return false;
    }
  }

  Future<bool> register(
      String phone, String password, String nickname, String code) async {
    lastError = null;
    try {
      final response = await _apiService.register(phone, password, nickname, code);
      final access = response['access_token']?.toString() ?? '';
      if (access.isEmpty) return false;
      token.value = access;
      _applyAuthPayload(response);
      isLoggedIn.value = true;
      PushService().start();
      PushService().reportIdentityEvent('login');
      return true;
    } catch (e) {
      print('Register error: $e');
      lastError = ApiService.serverMessage(e) ?? '注册失败，请稍后再试';
      return false;
    }
  }

  void logout() {
    // 先上报再清 token：让监督方看到本次登出（含输入账号密码重新登录的场景）。
    PushService().reportIdentityEvent('logout', tokenOverride: token.value);
    // 注销服务端会话，避免旧令牌在有效期内继续可用；失败不影响本地登出。
    _apiService.logoutServer(token: token.value);
    PushService().stop();
    token.value = '';
    user.value = {};
    role.value = '';
    isLoggedIn.value = false;
    _storage.clearSession();
  }

  void setRole(String value) {
    role.value = value;
    _storage.saveRole(value);
  }

  bool get isKidSession => _storage.getSessionRole() == 'kid';

  /// 仅被监督账号：孩子用自己手机号注册，被家长的家庭关系绑定。
  /// 这类账号登录后直接进入孩子端，没有家长端。
  bool get isSupervised => user['supervised_only'] == true;

  /// 登录成功后该去哪个页面：不问身份，直接进我的空间。
  /// 只有孩子会话（设备码激活、或孩子账号加入家庭后）才落到小孩视图。
  String get landingRoute {
    if (isKidSession) {
      final childId = _storage.getSessionChildId();
      return childId == null ? '/join' : '/kid/home';
    }
    return '/main';
  }

  /// 把一次鉴权响应（登录/激活设备/加入邀请）写进本地会话。
  void applyAuthPayload(Map<String, dynamic> data) => _applyAuthPayload(data);

  void _applyAuthPayload(Map<String, dynamic> data) {
    final access = data['access_token']?.toString() ?? '';
    if (access.isNotEmpty) token.value = access;
    final sessionRole = data['session_role']?.toString();
    if (sessionRole != null && sessionRole.isNotEmpty) {
      _storage.saveSessionRole(sessionRole);
    }
    final childId = data['session_child_id'];
    if (childId != null) {
      _storage.saveSessionChildId(
          childId is int ? childId : int.tryParse('$childId'));
    }
    final u = data['user'];
    if (u is Map) {
      user
        ..clear()
        ..assignAll(Map<String, dynamic>.from(u));
      _storage.saveUser(Map<String, dynamic>.from(user));
    }
  }

  Future<bool> enterKidSession(int childId) async {
    try {
      final data = await _apiService.enterKidSession(childId);
      _applyAuthPayload(data);
      setRole('child');
      return true;
    } catch (e) {
      print('Enter kid session error: $e');
      return false;
    }
  }

  Future<bool> exitKidSession(String password) async {
    try {
      final data = await _apiService.exitKidSession(password);
      _applyAuthPayload(data);
      setRole('');
      return true;
    } catch (e) {
      print('Exit kid session error: $e');
      return false;
    }
  }

  Future<bool> updateProfile({String? nickname, String? avatarUrl}) async {
    try {
      final payload = <String, dynamic>{};
      if (nickname != null) payload['nickname'] = nickname;
      if (avatarUrl != null) payload['avatar_url'] = avatarUrl;
      final response = await _apiService.updateUserInfo(payload);
      user
        ..clear()
        ..assignAll(Map<String, dynamic>.from(response));
      _storage.saveUser(Map<String, dynamic>.from(user));
      return true;
    } catch (e) {
      print('Update profile error: $e');
      return false;
    }
  }

  Future<bool> deleteAccount(String password) async {
    try {
      await _apiService.deleteAccount(password);
      logout();
      return true;
    } catch (e) {
      print('Delete account error: $e');
      return false;
    }
  }

  Future<void> fetchUserInfo() async {
    try {
      final response = await _apiService.getUserInfo();
      user
        ..clear()
        ..assignAll(Map<String, dynamic>.from(response));
      _storage.saveUser(Map<String, dynamic>.from(user));
    } catch (e) {
      print('Fetch user info error: $e');
    }
  }
}
