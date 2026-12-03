import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/kid_decor.dart';
import 'package:babygo_front/widgets/parent_gate.dart';

class RoleSelectView extends StatefulWidget {
  @override
  _RoleSelectViewState createState() => _RoleSelectViewState();
}

class _RoleSelectViewState extends State<RoleSelectView> {
  final ChildController _childController = Get.find();
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: KidBackdrop(
        colors: const [AppTokens.skyTop, AppTokens.skyBottom],
        kidMode: true,
        child: SafeArea(
          child: Stack(
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(28),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  width: 118,
                                  height: 118,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withOpacity(0.16),
                                  ),
                                ),
                                Container(
                                  width: 100,
                                  height: 100,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(50),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black12,
                                        blurRadius: 15,
                                        spreadRadius: 3,
                                      ),
                                    ],
                                  ),
                                  child: const Center(
                                    child: Icon(
                                      Icons.star,
                                      size: 50,
                                      color: AppTokens.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              '今天想怎么玩？',
                              style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: 1,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              '选一个身份，开启你的成长冒险',
                              style:
                                  TextStyle(fontSize: 14, color: Colors.white),
                            ),
                            const SizedBox(height: 30),
                            PressableCard(
                              onTap: _isLoading
                                  ? null
                                  : () => _selectRole('parent'),
                              colors: const [
                                Color(0xFFFFFFFF),
                                Color(0xFFF1F3FF)
                              ],
                              child: Row(
                                children: [
                                  Container(
                                    width: 66,
                                    height: 66,
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [
                                          AppTokens.primary,
                                          AppTokens.skyBottom
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(20),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppTokens.primary
                                              .withOpacity(0.3),
                                          blurRadius: 16,
                                          offset: const Offset(0, 8),
                                        ),
                                      ],
                                    ),
                                    child: const Icon(
                                        Icons.family_restroom_rounded,
                                        size: 34,
                                        color: Colors.white),
                                  ),
                                  const SizedBox(width: 16),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '我是家长',
                                          style: TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w800,
                                            color: AppTokens.textPrimary,
                                          ),
                                        ),
                                        SizedBox(height: 4),
                                        Text(
                                          '管理任务、奖励和宝宝档案',
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: AppTokens.textSecondary),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(Icons.arrow_forward_ios_rounded,
                                      size: 16, color: AppTokens.primary),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            PressableCard(
                              onTap: _isLoading
                                  ? null
                                  : () => _selectRole('child'),
                              colors: const [
                                Color(0xFFFFFFFF),
                                Color(0xFFFFF1E6)
                              ],
                              child: Row(
                                children: [
                                  Container(
                                    width: 66,
                                    height: 66,
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [
                                          AppTokens.kidPrimary,
                                          AppTokens.kidPink
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(20),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppTokens.kidPrimary
                                              .withOpacity(0.3),
                                          blurRadius: 16,
                                          offset: const Offset(0, 8),
                                        ),
                                      ],
                                    ),
                                    child: const Icon(Icons.child_care_rounded,
                                        size: 34, color: Colors.white),
                                  ),
                                  const SizedBox(width: 16),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '我是宝宝',
                                          style: TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w800,
                                            color: AppTokens.textPrimary,
                                          ),
                                        ),
                                        SizedBox(height: 4),
                                        Text(
                                          '打卡、专注、攒星星换奖励',
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: AppTokens.textSecondary),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(Icons.arrow_forward_ios_rounded,
                                      size: 16, color: AppTokens.kidPrimary),
                                ],
                              ),
                            ),
                            const SizedBox(height: 26),
                            if (_isLoading)
                              const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2),
                              )
                            else
                              TextButton(
                                onPressed: () {
                                  Get.find<UserController>().logout();
                                  Get.offAllNamed('/login');
                                },
                                child: const Text(
                                  '切换账号',
                                  style: TextStyle(color: Colors.white70),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              Positioned(
                top: 10,
                left: 16,
                child: _backToLoginButton(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 角色选择是登录后的第一站，栈里已经没有上一页，
  /// 这里的返回等价于「换一个账号登录」。
  Widget _backToLoginButton() {
    return Material(
      color: Colors.white.withOpacity(0.24),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          Get.find<UserController>().logout();
          Get.offAllNamed('/login');
        },
        child: const SizedBox(
          width: 40,
          height: 40,
          child: Icon(Icons.arrow_back_rounded, size: 22, color: Colors.white),
        ),
      ),
    );
  }

  void _selectRole(String role) async {
    final user = Get.find<UserController>();
    if (role == 'parent' && user.isKidSession) {
      final ok = await ParentGate.challenge(
        title: '回到家长控制',
        message: '请输入家长密码，确认后再进入家长端',
        exchangeToParent: true,
      );
      if (!ok) {
        Get.snackbar('未通过', '需要正确的家长密码才能进入家长端',
            snackPosition: SnackPosition.BOTTOM);
        return;
      }
    }
    user.setRole(role);

    if (role == 'parent') {
      setState(() => _isLoading = true);
      try {
        await _childController.fetchChildren();
      } catch (e) {
        print('Fetch children error: $e');
      } finally {
        setState(() => _isLoading = false);
      }
      Get.offAllNamed('/home');
    } else {
      Get.find<UserController>().setRole('child');
      await _fetchChildren();
    }
  }

  Future<void> _fetchChildren() async {
    setState(() => _isLoading = true);
    try {
      await _childController.fetchChildren();
      if (_childController.children.isNotEmpty) {
        Get.toNamed('/kid/select');
      } else {
        Get.snackbar('提示', '暂无儿童档案，请先在家长端添加',
            snackPosition: SnackPosition.BOTTOM);
        Get.offAllNamed('/home');
      }
    } catch (e) {
      print('Fetch children error: $e');
      Get.snackbar('错误', '获取儿童列表失败', snackPosition: SnackPosition.BOTTOM);
    } finally {
      setState(() => _isLoading = false);
    }
  }
}
