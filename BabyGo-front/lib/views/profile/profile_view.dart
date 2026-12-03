import 'package:flutter/material.dart';
import 'package:babygo_front/widgets/app_back_button.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/config/app_version.dart';
import 'package:babygo_front/theme/app_theme.dart';

class ProfileView extends StatefulWidget {
  @override
  _ProfileViewState createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  final UserController _userController = Get.find();

  @override
  void initState() {
    super.initState();
    if (_userController.user.isEmpty) {
      _userController.fetchUserInfo();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('个人中心'),
        backgroundColor: AppTokens.primary,
      ),
      body: Column(
        children: [
          Container(
            color: AppTokens.primary,
            padding: EdgeInsets.all(32),
            width: double.infinity,
            child: Column(
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  padding: EdgeInsets.all(6),
                  child: Image.asset('assets/images/mascot.png', fit: BoxFit.contain),
                ),
                SizedBox(height: 16),
                Obx(() {
                  return Text(
                    Safe.str(_userController.user['nickname'], '用户'),
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                  );
                }),
                SizedBox(height: 8),
                Obx(() {
                  return Text(
                    Safe.str(_userController.user['phone']),
                    style: TextStyle(fontSize: 14, color: Colors.white70),
                  );
                }),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                ListTile(
                  leading: Icon(Icons.child_care, color: AppTokens.primary),
                  title: Text('儿童档案'),
                  trailing: Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => Get.toNamed('/child/list'),
                ),
                Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.visibility, color: AppTokens.primary),
                  title: Text('今日督导'),
                  trailing: Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => Get.toNamed('/family/supervise'),
                ),
                Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.bar_chart, color: AppTokens.primary),
                  title: Text('成长统计'),
                  trailing: Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => Get.toNamed('/stats'),
                ),
                Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.settings, color: AppTokens.primary),
                  title: Text('设置与更新'),
                  trailing: Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => Get.toNamed('/settings'),
                ),
                Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.info, color: AppTokens.primary),
                  title: Text('关于我们'),
                  trailing: Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: _showAboutDialog,
                ),
                Divider(height: 1),
                SizedBox(height: 30),
                Center(
                  child: ElevatedButton(
                    onPressed: _logout,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      padding: EdgeInsets.symmetric(horizontal: 40, vertical: 12),
                    ),
                    child: Text('退出登录', style: TextStyle(color: Colors.white)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _logout() {
    Get.dialog(
      AlertDialog(
        title: Text('确认退出'),
        content: Text('确定要退出登录吗？'),
        actions: [
          TextButton(onPressed: () => Get.back(), child: Text('取消')),
          TextButton(
            onPressed: () {
              _userController.logout();
              Get.offAllNamed('/login');
            },
            child: Text('确定'),
          ),
        ],
      ),
    );
  }

  void _showAboutDialog() {
    Get.dialog(
      AlertDialog(
        title: Text('关于我们'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('小成长星'),
            Text('儿童成长激励打卡App'),
            SizedBox(height: 10),
            Text('版本: ${AppVersion.label}'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: Text('确定')),
        ],
      ),
    );
  }
}
