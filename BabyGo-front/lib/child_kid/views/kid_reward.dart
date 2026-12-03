import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/reward_controller.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/kid_decor.dart';

class KidRewardView extends StatefulWidget {
  @override
  _KidRewardViewState createState() => _KidRewardViewState();
}

class _KidRewardViewState extends State<KidRewardView> {
  final RewardController _rewardController = Get.find();
  final ChildController _childController = Get.find();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    await _rewardController.fetchRewards();
  }

  @override
  Widget build(BuildContext context) {
    return KidPageScaffold(
      title: '兑换奖励',
      color: AppTokens.kidBlue,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _buildScoreHeader(),
            const SizedBox(height: 20),
            _buildRewardList(),
          ],
        ),
      ),
    );
  }

  Widget _buildScoreHeader() {
    return Card(
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Row(
          children: [
            Container(
              width: 55,
              height: 55,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppTokens.kidPrimary, AppTokens.kidSkyTop],
                ),
                borderRadius: BorderRadius.circular(27),
                boxShadow: [
                  BoxShadow(
                      color: AppTokens.kidPrimary.withOpacity(0.3),
                      blurRadius: 15),
                ],
              ),
              child: const Center(
                child: Icon(Icons.star, size: 30, color: Colors.white),
              ),
            ),
            SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('我的星星',
                      style: TextStyle(fontSize: 16, color: Colors.grey[600])),
                  Obx(() {
                    final child =
                        _childController.selectedChild.value.isNotEmpty
                            ? _childController.selectedChild.value
                            : (_childController.children.isNotEmpty
                                ? _childController.children[0]
                                : {'available_score': 0});
                    return Text(
                      '${child['available_score']}',
                      style: const TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.bold,
                        color: AppTokens.kidPrimary,
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRewardList() {
    return Obx(() {
      if (_rewardController.isLoading.value) {
        return Center(child: CircularProgressIndicator());
      }
      if (_rewardController.rewards.isEmpty) {
        return Center(
          child: Column(
            children: [
              Icon(Icons.card_giftcard, size: 48, color: Colors.grey[300]),
              SizedBox(height: 16),
              Text('还没有奖励', style: TextStyle(color: Colors.grey[500])),
              Text('请让爸爸妈妈添加奖励吧'),
            ],
          ),
        );
      }
      return GridView.builder(
        shrinkWrap: true,
        physics: NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisExtent: 256,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: _rewardController.rewards.length,
        itemBuilder: (context, index) {
          final reward = _rewardController.rewards[index];
          return _rewardCard(reward);
        },
      );
    });
  }

  Widget _rewardCard(Map<String, dynamic> reward) {
    final child = _childController.selectedChild.value.isNotEmpty
        ? _childController.selectedChild.value
        : (_childController.children.isNotEmpty
            ? _childController.children[0]
            : {'available_score': 0});
    final canExchange =
        (child['available_score'] ?? 0) >= reward['required_score'];

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              height: 60,
              decoration: BoxDecoration(
                color: Color(0xFF4facfe).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Icon(Icons.card_giftcard,
                    size: 28, color: Color(0xFF4facfe)),
              ),
            ),
            SizedBox(height: 12),
            Text(
              reward['reward_name'],
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 4),
            Text(
              reward['description'] ?? '',
              style: TextStyle(fontSize: 12, color: Colors.grey[500]),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            SizedBox(height: 12),
            Container(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: canExchange ? () => _exchangeReward(reward) : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      canExchange ? Color(0xFF4facfe) : Colors.grey[300],
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                  padding: EdgeInsets.symmetric(vertical: 10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.star, size: 16, color: Colors.yellow),
                    SizedBox(width: 4),
                    Text(
                      '${reward['required_score']}星星',
                      style: TextStyle(fontSize: 14, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
            if (!canExchange) SizedBox(height: 8),
            if (!canExchange)
              Text(
                '星星不够哦，继续努力！',
                style: TextStyle(fontSize: 12, color: Colors.red),
              ),
          ],
        ),
      ),
    );
  }

  void _exchangeReward(Map<String, dynamic> reward) {
    final child = _childController.selectedChild.value.isNotEmpty
        ? _childController.selectedChild.value
        : (_childController.children.isNotEmpty
            ? _childController.children[0]
            : null);

    if (child == null) {
      Get.snackbar('提示', '请先添加儿童', snackPosition: SnackPosition.BOTTOM);
      return;
    }

    Get.dialog(
      AlertDialog(
        title: Text('兑换 ${reward['reward_name']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.star, color: Colors.yellow),
                SizedBox(width: 8),
                Text('将消耗 ${reward['required_score']} 星星'),
              ],
            ),
            SizedBox(height: 10),
            Text('需要等待爸爸妈妈审批哦~'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: Text('再想想'),
          ),
          TextButton(
            onPressed: () async {
              final success = await _rewardController.createExchange(
                  child['id'], reward['id']);
              if (success) {
                Get.back();
                Get.snackbar('成功', '兑换申请已提交，等待审批',
                    snackPosition: SnackPosition.BOTTOM);
              } else {
                Get.snackbar('错误', '兑换失败', snackPosition: SnackPosition.BOTTOM);
              }
            },
            child: Text('确认兑换'),
          ),
        ],
      ),
    );
  }
}
