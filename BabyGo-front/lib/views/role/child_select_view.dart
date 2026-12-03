import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/routes/app_nav.dart';
import 'package:babygo_front/routes/app_routes.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/kid_decor.dart';

class ChildSelectView extends StatelessWidget {
  final ChildController _childController = Get.find();

  ChildSelectView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: KidBackdrop(
        colors: const [AppTokens.kidSkyTop, AppTokens.kidSkyBottom],
        kidMode: true,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () =>
                          AppNav.back(fallback: AppRoutes.ROLE_SELECT),
                      tooltip: '返回',
                      icon: const Icon(Icons.arrow_back_ios_new_rounded,
                          color: Colors.white),
                    ),
                    const Expanded(
                      child: Text(
                        '今天我是谁？',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 42),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 28, vertical: 8),
                child: Text(
                  '点一下你的头像，出发去收集星星吧！',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.white),
                ),
              ),
              Expanded(
                child: Obx(() {
                  if (_childController.children.isEmpty) {
                    return const Center(
                      child: Text('暂无儿童档案，请先让爸爸妈妈添加',
                          style: TextStyle(color: Colors.white)),
                    );
                  }
                  return GridView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      mainAxisExtent: 218,
                    ),
                    itemCount: _childController.children.length,
                    itemBuilder: (context, index) {
                      final child = _childController.children[index];
                      final score = child['available_score'] ?? 0;
                      return PressableCard(
                        onTap: () => _selectChild(child),
                        colors: const [Colors.white, Color(0xFFFFF8EC)],
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 68,
                              height: 68,
                              decoration: BoxDecoration(
                                color: const Color(0xFFffe082),
                                borderRadius: BorderRadius.circular(34),
                              ),
                              child: const Center(
                                child: Icon(
                                  Icons.child_care,
                                  size: 32,
                                  color: Color(0xFFf5a623),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              '${child['name'] ?? ''}',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: AppTokens.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${child['age'] ?? 0} 岁',
                              style: const TextStyle(
                                  fontSize: 12, color: AppTokens.textSecondary),
                            ),
                            const SizedBox(height: 10),
                            KidChip(
                              text: '$score 颗星星',
                              color: AppTokens.kidPrimary,
                              icon: Icons.star_rounded,
                            ),
                          ],
                        ),
                      );
                    },
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _selectChild(Map<String, dynamic> child) async {
    _childController.selectChild(child);
    final id = child['id'];
    final childId = id is int ? id : int.tryParse('$id');
    if (childId == null) {
      Get.snackbar('提示', '儿童信息有误，请重试', snackPosition: SnackPosition.BOTTOM);
      return;
    }
    final ok = await Get.find<UserController>().enterKidSession(childId);
    if (!ok) {
      Get.snackbar('提示', '进入儿童模式失败，请检查网络后重试',
          snackPosition: SnackPosition.BOTTOM);
      return;
    }
    Get.offAllNamed('/kid/home');
  }
}
