import 'package:get/get.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/utils/storage_util.dart';

class ChildController extends GetxController {
  final ApiService _apiService = Get.find();
  final StorageUtil _storage = StorageUtil();
  
  RxList<dynamic> children = [].obs;
  RxMap<String, dynamic> selectedChild = RxMap<String, dynamic>({});
  RxBool isLoading = false.obs;

  @override
  void onInit() {
    super.onInit();
    final currentChild = _storage.getCurrentChild();
    if (currentChild != null) {
      print('ChildController: Loaded currentChild from storage: ${currentChild['id']} - ${currentChild['name']}');
      selectedChild.assignAll(currentChild);
    } else {
      print('ChildController: No currentChild in storage');
    }
  }

  Future<void> fetchChildren() async {
    isLoading.value = true;
    try {
      final list = await _apiService.getChildren();
      children.assignAll(list is List ? list : []);
      // 用最新列表同步当前选中儿童，避免本地缓存缺字段 / 已删除导致下拉崩溃
      if (selectedChild.isNotEmpty && selectedChild['id'] != null) {
        Map<String, dynamic>? matched;
        final selectedId = selectedChild['id'].toString();
        for (final c in children) {
          if (c is Map && c['id']?.toString() == selectedId) {
            matched = Map<String, dynamic>.from(c);
            break;
          }
        }
        if (matched != null) {
          selectChild(matched);
        } else if (children.isNotEmpty) {
          selectChild(Map<String, dynamic>.from(children.first as Map));
        } else {
          clearSelectedChild();
        }
      } else if (children.isNotEmpty && selectedChild.isEmpty) {
        selectChild(Map<String, dynamic>.from(children.first as Map));
      }
    } catch (e) {
      print('Fetch children error: $e');
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> createChild(Map<String, dynamic> data) async {
    try {
      await _apiService.createChild(data);
      await fetchChildren();
      return true;
    } catch (e) {
      print('Create child error: $e');
      return false;
    }
  }

  Future<bool> updateChild(int id, Map<String, dynamic> data) async {
    try {
      await _apiService.updateChild(id, data);
      await fetchChildren();
      return true;
    } catch (e) {
      print('Update child error: $e');
      return false;
    }
  }

  Future<bool> deleteChild(int id) async {
    try {
      await _apiService.deleteChild(id);
      await fetchChildren();
      return true;
    } catch (e) {
      print('Delete child error: $e');
      return false;
    }
  }

  void selectChild(Map<String, dynamic> child) {
    final next = Map<String, dynamic>.from(child);
    // 避免 clear()+assignAll 先把 map 置空，触发 ever 监听里再次 selectChild 死循环卡死
    if (_isSameChildSnapshot(selectedChild, next)) {
      return;
    }
    selectedChild.value = next;
    _storage.saveCurrentChild(next);
  }

  void clearSelectedChild() {
    if (selectedChild.isEmpty) return;
    selectedChild.value = <String, dynamic>{};
    _storage.saveCurrentChild(null);
  }

  bool _isSameChildSnapshot(Map a, Map b) {
    if (a['id']?.toString() != b['id']?.toString()) return false;
    if (a['name']?.toString() != b['name']?.toString()) return false;
    if (a['available_score']?.toString() != b['available_score']?.toString()) return false;
    if (a['total_score']?.toString() != b['total_score']?.toString()) return false;
    if (a['avatar_url']?.toString() != b['avatar_url']?.toString()) return false;
    return true;
  }
}
