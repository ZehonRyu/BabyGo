import 'package:get/get.dart';
import 'package:babygo_front/services/api_service.dart';

class RewardController extends GetxController {
  final ApiService _apiService = Get.find();
  
  RxList<dynamic> rewards = [].obs;
  RxList<dynamic> exchanges = [].obs;
  RxList<dynamic> scoreFlows = [].obs;
  RxBool isLoading = false.obs;

  Future<void> fetchRewards() async {
    isLoading.value = true;
    try {
      rewards.value = await _apiService.getRewardConfigs();
    } catch (e) {
      print('Fetch rewards error: $e');
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> fetchExchanges(int? status) async {
    try {
      exchanges.value = await _apiService.getExchanges(status);
    } catch (e) {
      print('Fetch exchanges error: $e');
    }
  }

  Future<bool> createExchange(int childId, int rewardId) async {
    try {
      await _apiService.createExchange(childId, rewardId);
      await fetchExchanges(null);
      return true;
    } catch (e) {
      print('Create exchange error: $e');
      return false;
    }
  }

  Future<bool> approveExchange(int exchangeId, int status, String remark) async {
    try {
      await _apiService.approveExchange(exchangeId, status, remark);
      await fetchExchanges(null);
      return true;
    } catch (e) {
      print('Approve exchange error: $e');
      return false;
    }
  }

  Future<void> fetchScoreFlows(int childId) async {
    try {
      scoreFlows.value = await _apiService.getScoreFlows(childId);
    } catch (e) {
      print('Fetch score flows error: $e');
    }
  }

  Future<bool> createReward(Map<String, dynamic> data) async {
    try {
      await _apiService.createReward(data);
      await fetchRewards();
      return true;
    } catch (e) {
      print('Create reward error: $e');
      return false;
    }
  }

  Future<bool> deleteReward(int id) async {
    try {
      await _apiService.deleteReward(id);
      await fetchRewards();
      return true;
    } catch (e) {
      print('Delete reward error: $e');
      return false;
    }
  }
}
