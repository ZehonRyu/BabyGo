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
      final u = response['user'];
      user
        ..clear()
        ..assignAll(u is Map ? Map<String, dynamic>.from(u) : {});
      isLoggedIn.value = true;
      _storage.saveUser(Map<String, dynamic>.from(user));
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
      final u = response['user'];
      user
        ..clear()
        ..assignAll(u is Map ? Map<String, dynamic>.from(u) : {});
      isLoggedIn.value = true;
      _storage.saveUser(Map<String, dynamic>.from(user));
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
