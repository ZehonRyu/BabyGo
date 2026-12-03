import 'package:get/get.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/utils/storage_util.dart';

class UserController extends GetxController {
  final ApiService _apiService = Get.find();
  final StorageUtil _storage = StorageUtil();
  
  RxString token = ''.obs;
  RxMap<String, dynamic> user = RxMap<String, dynamic>({});
  RxBool isLoggedIn = false.obs;
  RxString role = ''.obs;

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

  Future<bool> login(String phone, String password) async {
    try {
      final response = await _apiService.login(phone, password);
      final access = response['access_token']?.toString() ?? '';
      if (access.isEmpty) return false;
      token.value = access;
      _applyAuthPayload(response);
      isLoggedIn.value = true;
      return true;
    } catch (e) {
      print('Login error: $e');
      return false;
    }
  }

  Future<bool> register(String phone, String password, String nickname) async {
    try {
      final response = await _apiService.register(phone, password, nickname);
      final access = response['access_token']?.toString() ?? '';
      if (access.isEmpty) return false;
      token.value = access;
      _applyAuthPayload(response);
      isLoggedIn.value = true;
      return true;
    } catch (e) {
      print('Register error: $e');
      return false;
    }
  }

  void logout() {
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

  void _applyAuthPayload(Map<String, dynamic> data) {
    final access = data['access_token']?.toString() ?? '';
    if (access.isNotEmpty) token.value = access;
    final sessionRole = data['session_role']?.toString();
    if (sessionRole != null && sessionRole.isNotEmpty) {
      _storage.saveSessionRole(sessionRole);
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
