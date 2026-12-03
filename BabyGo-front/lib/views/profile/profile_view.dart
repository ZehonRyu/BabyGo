import 'package:flutter/material.dart';
import 'package:babygo_front/widgets/app_back_button.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/config/app_version.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/widgets/app_form_sheet.dart';
import 'package:babygo_front/widgets/app_text_field.dart';
import 'package:image_picker/image_picker.dart';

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
                GestureDetector(
                  onTap: _editProfile,
                  child: Obx(() {
                    final avatar = Safe.str(_userController.user['avatar_url']);
                    return Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        image: avatar.startsWith('http')
                            ? DecorationImage(
                                image: NetworkImage(avatar),
                                fit: BoxFit.cover,
                              )
                            : null,
                      ),
                      padding: avatar.startsWith('http') ? EdgeInsets.zero : const EdgeInsets.all(6),
                      child: avatar.startsWith('http')
                          ? null
                          : Image.asset('assets/images/mascot.png', fit: BoxFit.contain),
                    );
                  }),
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
                  leading: Icon(Icons.edit, color: AppTokens.primary),
                  title: Text('昵称和头像'),
                  trailing: Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: _editProfile,
                ),
                Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.privacy_tip_outlined, color: AppTokens.primary),
                  title: Text('隐私政策'),
                  trailing: Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => Get.toNamed('/legal/privacy'),
                ),
                Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.article_outlined, color: AppTokens.primary),
                  title: Text('用户协议'),
                  trailing: Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => Get.toNamed('/legal/agreement'),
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


  Future<void> _editProfile() async {
    final nameCtrl = TextEditingController(
      text: Safe.str(_userController.user['nickname'], ''),
    );
    String? avatarUrl = Safe.str(_userController.user['avatar_url']);
    if (avatarUrl.isEmpty) avatarUrl = null;

    await showAppFormSheet(
      context: context,
      title: '编辑个人资料',
      subtitle: '头像在未配置对象存储时仅保存为服务器本地预览',
      icon: Icons.person_outline,
      submitText: '保存',
      children: [
        StatefulBuilder(
          builder: (ctx, setLocal) {
            return Column(
              children: [
                GestureDetector(
                  onTap: () async {
                    try {
                      final picked = await ImagePicker().pickImage(
                        source: ImageSource.gallery,
                        imageQuality: 85,
                        maxWidth: 800,
                      );
                      if (picked == null) return;
                      final uploaded =
                          await Get.find<ApiService>().uploadImage(picked.path);
                      final url = uploaded['url']?.toString() ?? '';
                      if (url.isEmpty) {
                        Get.snackbar('提示', '头像暂时不能上传，请稍后再试',
                            snackPosition: SnackPosition.BOTTOM);
                        return;
                      }
                      setLocal(() => avatarUrl = url);
                    } catch (_) {
                      Get.snackbar('提示', '头像暂时不能上传，请稍后再试',
                          snackPosition: SnackPosition.BOTTOM);
                    }
                  },
                  child: CircleAvatar(
                    radius: 36,
                    backgroundImage: (avatarUrl ?? '').startsWith('http')
                        ? NetworkImage(avatarUrl!)
                        : null,
                    child: (avatarUrl ?? '').startsWith('http')
                        ? null
                        : const Icon(Icons.add_a_photo_outlined),
                  ),
                ),
                const SizedBox(height: 8),
                const Text('点击更换头像', style: TextStyle(fontSize: 12, color: Colors.grey)),
                const SizedBox(height: 16),
                AppTextField(
                  controller: nameCtrl,
                  label: '昵称',
                  hint: '怎么称呼你',
                  maxLength: 20,
                ),
              ],
            );
          },
        ),
      ],
      onSubmit: () async {
        final name = nameCtrl.text.trim();
        if (name.isEmpty) {
          Get.snackbar('提示', '请填写昵称', snackPosition: SnackPosition.BOTTOM);
          return false;
        }
        final ok = await _userController.updateProfile(
          nickname: name,
          avatarUrl: avatarUrl,
        );
        if (ok) {
          Get.snackbar('已保存', '个人资料已更新', snackPosition: SnackPosition.BOTTOM);
        } else {
          Get.snackbar('失败', '暂时没能保存，请稍后再试', snackPosition: SnackPosition.BOTTOM);
        }
        return ok;
      },
    );
    nameCtrl.dispose();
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
