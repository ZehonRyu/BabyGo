import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/kid_decor.dart';

class KidPromiseView extends StatefulWidget {
  @override
  _KidPromiseViewState createState() => _KidPromiseViewState();
}

class _KidPromiseViewState extends State<KidPromiseView> {
  final ChildController _childController = Get.find();
  final ApiService _apiService = Get.find();
  final RxList<dynamic> promises = [].obs;
  final RxBool isLoading = false.obs;

  @override
  void initState() {
    super.initState();
    fetchPromises();
  }

  void fetchPromises() async {
    isLoading.value = true;
    try {
      final childId = _childController.selectedChild.value.isNotEmpty
          ? _childController.selectedChild.value['id']
          : (_childController.children.isNotEmpty
              ? _childController.children[0]['id']
              : null);
      promises.value = await _apiService.getPromises(childId);
    } catch (e) {
      print('Fetch promises error: $e');
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> _acceptPromise(int id) async {
    try {
      await _apiService.acceptPromise(id);
      Get.snackbar('真棒', '承诺已确认，一起加油！', snackPosition: SnackPosition.BOTTOM);
      fetchPromises();
    } catch (e) {
      Get.snackbar('提示', '确认失败: $e', snackPosition: SnackPosition.BOTTOM);
    }
  }

  @override
  Widget build(BuildContext context) {
    return KidPageScaffold(
      title: '亲子承诺书',
      color: AppTokens.kidGreen,
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            _buildIntroCard(),
            SizedBox(height: 20),
            Obx(() {
              if (isLoading.value) {
                return Center(child: CircularProgressIndicator());
              }
              if (promises.isEmpty) {
                return Center(
                  child: Column(
                    children: [
                      Icon(Icons.description,
                          size: 48, color: Colors.grey[300]),
                      SizedBox(height: 16),
                      Text('还没有承诺书', style: TextStyle(color: Colors.grey[500])),
                      Text('和爸爸妈妈一起制定吧'),
                    ],
                  ),
                );
              }
              return ListView.builder(
                shrinkWrap: true,
                physics: NeverScrollableScrollPhysics(),
                itemCount: promises.length,
                itemBuilder: (context, index) {
                  final promise = promises[index];
                  return _promiseCard(Map<String, dynamic>.from(promise));
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildIntroCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFB9F0CE), width: 2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x141B9A54),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: Color(0xFFE6F9EE),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.family_restroom_rounded,
                size: 32, color: Color(0xFF1B9A54)),
          ),
          const SizedBox(height: 12),
          const Text(
            '亲子承诺书',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w900,
              color: Color(0xFF14764A),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '这是我们和爸爸妈妈一起许下的承诺，要努力完成哦！',
            style: TextStyle(
                fontSize: 13.5, height: 1.5, color: Color(0xFF5A6B62)),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _promiseCard(Map<String, dynamic> promise) {
    final accepted = promise['kid_accepted'] == true;
    final reward =
        (promise['reward_rule'] ?? promise['reward'] ?? '').toString();
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 45,
                  height: 45,
                  decoration: BoxDecoration(
                    color: Color(0xFF43e97b).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Icon(Icons.check_circle,
                        size: 24, color: Color(0xFF43e97b)),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    promise['title'] ?? '',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: accepted ? Colors.green[50] : Colors.orange[50],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    accepted ? '已确认' : '待确认',
                    style: TextStyle(
                      fontSize: 12,
                      color: accepted ? Colors.green[800] : Colors.orange[800],
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 12),
            Padding(
              padding: EdgeInsets.only(left: 57),
              child: Text(
                promise['content'] ?? '',
                style: TextStyle(fontSize: 14, color: Colors.grey[600]),
              ),
            ),
            if (reward.isNotEmpty) ...[
              SizedBox(height: 10),
              Padding(
                padding: EdgeInsets.only(left: 57),
                child: Row(
                  children: [
                    Icon(Icons.star, size: 16, color: Colors.amber),
                    SizedBox(width: 4),
                    Expanded(
                      child: Text('完成奖励: $reward',
                          style: TextStyle(fontSize: 14, color: Colors.green)),
                    ),
                  ],
                ),
              ),
            ],
            if (!accepted) ...[
              SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _acceptPromise(promise['id']),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Color(0xFF43e97b),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text('我答应！'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
