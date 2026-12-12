import 'package:get/get.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/controllers/child_controller.dart';

class TaskController extends GetxController {
  final ApiService _apiService = Get.find();

  RxList<dynamic> tasks = [].obs;
  RxList<dynamic> checkRecords = [].obs;
  RxList<dynamic> checkRewardConfigs = [].obs;
  RxBool isLoading = false.obs;

  Future<void> fetchTasks(int? childId) async {
    isLoading.value = true;
    try {
      tasks.value = await _apiService.getTasks(childId);
    } catch (e) {
      print('Fetch tasks error: $e');
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> createTask(Map<String, dynamic> data) async {
    try {
      await _apiService.createTask(data);
      await fetchTasks(null);
      return true;
    } catch (e) {
      print('Create task error: $e');
      return false;
    }
  }

  Future<bool> deleteTask(int id) async {
    try {
      await _apiService.deleteTask(id);
      await fetchTasks(null);
      return true;
    } catch (e) {
      print('Delete task error: $e');
      return false;
    }
  }

  /// 当前打卡主体：null 表示孩子模式，否则传 {'subject_type':'user'} 给自己记。
  Map<String, dynamic>? checkSubject;

  Future<void> fetchCheckRecords(dynamic childId, {Map<String, dynamic>? subject}) async {
    try {
      final Map<String, dynamic>? useSubject = subject ?? checkSubject;
      final List<dynamic> records;
      if (useSubject != null) {
        records = await _apiService.getCheckRecords(0, subject: useSubject);
      } else {
        final int id = childId is int
            ? childId
            : (childId is num ? childId.toInt() : int.parse(childId.toString()));
        records = await _apiService.getCheckRecords(id);
      }
      checkRecords.assignAll(records);
      print('Fetched ${checkRecords.length} check records');
    } catch (e) {
      print('Fetch check records error: $e');
      Get.snackbar('错误', '加载打卡记录失败: $e', snackPosition: SnackPosition.BOTTOM);
    }
  }

  Future<bool> createCheckRecord(Map<String, dynamic> data) async {
    try {
      final response = await _apiService.createCheckRecord(data);
      await fetchCheckRecords(data['child_id'] ?? 0, subject: checkSubject);
      // 打卡后刷新儿童列表（fetchChildren 内部会按需同步 selectedChild，勿再二次 selectChild）
      try {
        final childController = Get.find<ChildController>();
        await childController.fetchChildren();
      } catch (e) {
        print('Refresh children after check error: $e');
      }
      // 显示获得的积分 / 待审提示
      final reviewStatus = response['review_status'] ?? 0;
      final pendingScore = response['pending_score'] ?? 0;
      final scoreChange = response['score_change'] ?? 0;
      if (reviewStatus == 1) {
        Get.snackbar('已提交', '打卡已提交，等待家长审核后发放 ${pendingScore} 颗星',
            snackPosition: SnackPosition.BOTTOM);
      } else if (scoreChange > 0) {
        Get.snackbar('成功', '打卡成功！获得 $scoreChange 颗星星',
            snackPosition: SnackPosition.BOTTOM);
      } else {
        Get.snackbar('成功', '打卡成功', snackPosition: SnackPosition.BOTTOM);
      }
      return true;
    } catch (e) {
      print('Create check record error: $e');
      final msg = e.toString();
      String tip = '打卡失败';
      if (msg.contains('上限')) tip = '今日次数用完啦，明天再来～';
      else if (msg.contains('未开启')) tip = '家长还没开放这个打卡哦';
      else if (msg.contains('detail')) {
        final m = RegExp(r'detail["\s:]+([^"\}\]]+)').firstMatch(msg);
        if (m != null) tip = m.group(1) ?? tip;
      }
      Get.snackbar('提示', tip, snackPosition: SnackPosition.BOTTOM);
      return false;
    }
  }

  Future<void> fetchCheckRewardConfigs() async {
    try {
      checkRewardConfigs.value = await _apiService.getCheckRewardConfigs();
    } catch (e) {
      print('Fetch check reward configs error: $e');
    }
  }

  Future<bool> updateCheckRewardConfig(int configId, double rewardScore) async {
    try {
      await _apiService.updateCheckRewardConfig(configId, {
        'reward_score': rewardScore,
      });
      await fetchCheckRewardConfigs();
      return true;
    } catch (e) {
      print('Update check reward config error: $e');
      return false;
    }
  }
}
