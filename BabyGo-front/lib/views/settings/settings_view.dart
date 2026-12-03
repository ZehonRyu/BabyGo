import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/config/app_config.dart';
import 'package:babygo_front/config/app_version.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/services/update_service.dart';
import 'package:babygo_front/utils/storage_util.dart';
import 'package:babygo_front/widgets/app_text_field.dart';
import 'package:babygo_front/widgets/app_back_button.dart';

class SettingsView extends StatefulWidget {
  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  final _storage = StorageUtil();
  final _update = Get.find<UpdateService>();
  final _user = Get.find<UserController>();

  late final TextEditingController _apiController;
  bool _kidLock = true;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _apiController = TextEditingController(
      text: _storage.getApiBaseUrlOverride() ?? AppConfig.apiBaseUrl,
    );
    _kidLock = _storage.getKidExitLockEnabled();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await _update.check(silent: true);
    if (!mounted) return;
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    _apiController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remote = _update.latest.value;
    final hasUpdate = remote != null && remote['has_update'] == true;

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('设置'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _section('账号'),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: Text(_user.user['nickname']?.toString() ?? '用户'),
                        subtitle: Text(_user.user['phone']?.toString() ?? ''),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: const Icon(Icons.child_care),
                        title: const Text('儿童退出需要家长密码'),
                        subtitle: const Text('开启后，孩子不能随意退回家长端或退出登录'),
                        value: _kidLock,
                        onChanged: (v) {
                          setState(() => _kidLock = v);
                          _storage.saveKidExitLockEnabled(v);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _section('服务器'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Column(
                      children: [
                        AppTextField(
                          controller: _apiController,
                          label: 'API 地址',
                          hint: '例如 http://192.168.1.8:8000/api',
                          prefixIcon: Icons.cloud_outlined,
                          keyboardType: TextInputType.url,
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.tonal(
                            onPressed: _saveApi,
                            child: const Text('保存并重启登录态'),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '修改后会退出到登录页。局域网部署时请填电脑 IP。',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _section('软件更新'),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.info_outline),
                        title: Text('当前版本 ${AppVersion.version} (${AppVersion.buildNumber})'),
                        subtitle: Text(
                          hasUpdate
                              ? '发现新版本 ${remote['latest_version']} (${remote['latest_build']})'
                              : '已是最新版本',
                        ),
                        trailing: Obx(() {
                          if (_update.checking.value) {
                            return const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            );
                          }
                          return TextButton(
                            onPressed: () async {
                              await _update.check();
                              setState(() {});
                            },
                            child: const Text('检查'),
                          );
                        }),
                      ),
                      if (hasUpdate) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${remote['release_notes'] ?? ''}',
                              style: TextStyle(color: Colors.grey.shade700, height: 1.4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: FilledButton.icon(
                            onPressed: () => _update.installOrOpen(remote),
                            icon: const Icon(Icons.system_update_alt),
                            label: const Text('下载更新包'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _section('关于'),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.star_outline),
                    title: const Text('小成长星'),
                    subtitle: const Text('儿童成长激励打卡'),
                    trailing: Text('v${AppVersion.version}'),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(title, style: TextStyle(fontSize: 13, color: Colors.grey.shade600, fontWeight: FontWeight.w600)),
    );
  }

  void _saveApi() {
    final url = _apiController.text.trim().replaceAll(RegExp(r'/+$'), '');
    if (url.isEmpty || !url.startsWith('http')) {
      Get.snackbar('提示', '请输入有效的 http(s) 地址', snackPosition: SnackPosition.BOTTOM);
      return;
    }
    final normalized = url.endsWith('/api') ? url : '$url/api';
    _storage.saveApiBaseUrlOverride(normalized);
    Get.snackbar('已保存', '请重新登录以连接新服务器', snackPosition: SnackPosition.BOTTOM);
    _user.logout();
    Get.offAllNamed('/login');
  }
}
