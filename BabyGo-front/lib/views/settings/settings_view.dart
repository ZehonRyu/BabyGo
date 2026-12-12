import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/config/app_config.dart';
import 'package:babygo_front/config/app_version.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/services/update_service.dart';
import 'package:babygo_front/theme/app_theme.dart';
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

  /// AI 自检结果：null 未测，否则是后端 /assistant/ping 的原话。
  Map<String, dynamic>? _aiState;
  bool _aiChecking = false;
  bool _aiOpen = false;

  Future<void> _checkAi() async {
    setState(() {
      _aiChecking = true;
      _aiError = null;
    });
    try {
      final data = await Get.find<ApiService>().assistantPing();
      if (mounted) setState(() => _aiState = data);
    } catch (e) {
      if (mounted) setState(() => _aiError = ApiService.serverMessage(e) ?? '连不上后端');
    } finally {
      if (mounted) setState(() => _aiChecking = false);
    }
  }

  String? _aiError;

  /// 把 AI 状态摊开给用户看：配没配、模型名、延迟、最后一条错误。
  /// 以前这些只写在后端日志里，配错了界面照常出草案，只是全部走了规则。
  Widget _aiCard() {
    final state = _aiState;
    final ok = state != null && state['ok'] == true;
    final configured = state?['configured'] == true;
    final color = state == null
        ? Colors.grey
        : (ok ? AppTokens.success : AppTokens.danger);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  state == null
                      ? Icons.help_outline
                      : (ok ? Icons.check_circle : Icons.error_outline),
                  size: 20,
                  color: color,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    state == null
                        ? '还没检查过'
                        : (ok
                            ? '模型可用 · ${_latency(state)}'
                            : (configured ? '模型调不通' : '没有配置模型')),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _aiChecking ? null : _checkAi,
                  child: Text(_aiChecking ? '检查中…' : '检查一下',
                      style: const TextStyle(fontSize: 12.5)),
                ),
              ],
            ),
            if (state != null) ...[
              const SizedBox(height: 2),
              Text(
                '${state['model'] ?? ''} · ${state['base_url'] ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 11, color: AppTokens.textSecondary),
              ),
            ],
            if ((state?['error'] ?? _aiError ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                (state?['error'] ?? _aiError).toString(),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: AppTokens.danger),
              ),
            ],
            if (!ok) ...[
              const SizedBox(height: 6),
              InkWell(
                onTap: () => setState(() => _aiOpen = !_aiOpen),
                child: Row(
                  children: [
                    Text(
                      _aiOpen ? '收起说明' : '怎么配？',
                      style: const TextStyle(
                          fontSize: 11.5, color: AppTokens.primary),
                    ),
                    Icon(
                      _aiOpen
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 16,
                      color: AppTokens.primary,
                    ),
                  ],
                ),
              ),
              if (_aiOpen)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    '模型只是在服务端调用，前端不保存任何 key。'
                    '在服务器 .env 里填 AI_BASE_URL / AI_API_KEY / AI_MODEL 三项，'
                    'AI_API_STYLE 留 auto 就能同时兼容 /v1/chat/completions 和 /v1/messages。'
                    '没配也能用，但只会给出规则拼出来的草案。',
                    style: TextStyle(
                        fontSize: 11,
                        height: 1.6,
                        color: AppTokens.textSecondary),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  String _latency(Map<String, dynamic> s) {
    final ms = s['latency_ms'];
    if (ms is num) return '${(ms / 1000).toStringAsFixed(1)} 秒';
    return '可用';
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
                        subtitle: Text(
                          _kidLock
                              ? '开启中：没密码退不出去，退出即回到家长空间'
                              : '关闭中：孩子可以自己退出，但会退出登录，需重新登录才能进来',
                        ),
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
                _section('小星（AI）'),
                _aiCard(),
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
                          child: Obx(() {
                            final downloading = _update.downloading.value;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (downloading) ...[
                                  LinearProgressIndicator(
                                    value: _update.progress.value <= 0 ? null : _update.progress.value,
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                FilledButton.icon(
                                  onPressed: downloading ? null : () => _update.downloadAndInstall(remote),
                                  icon: const Icon(Icons.system_update_alt),
                                  label: Text(downloading ? '正在下载更新' : '立即更新'),
                                ),
                              ],
                            );
                          }),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _section('关于与条款'),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.star_outline),
                        title: const Text('小成长星'),
                        subtitle: const Text('儿童成长激励打卡'),
                        trailing: Text('v${AppVersion.version}'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.privacy_tip_outlined),
                        title: const Text('隐私政策'),
                        subtitle: const Text('当前为上架前占位说明'),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                        onTap: () => Get.toNamed('/legal/privacy'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.article_outlined),
                        title: const Text('用户协议'),
                        subtitle: const Text('当前为上架前占位说明'),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                        onTap: () => Get.toNamed('/legal/agreement'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _section('账号注销'),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.person_off_outlined, color: Colors.red),
                    title: const Text('注销账号'),
                    subtitle: const Text('将删除家庭账号及名下儿童、打卡等数据，且不可恢复'),
                    onTap: _deleteAccount,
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


  Future<void> _deleteAccount() async {
    final passwordCtrl = TextEditingController();
    var submitting = false;
    var error = '';
    final confirmed = await Get.dialog<bool>(
      StatefulBuilder(
        builder: (context, setLocal) {
          return AlertDialog(
            title: const Text('确认注销账号？'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '注销后，家庭账号、儿童档案、打卡和积分记录都会被删除，且无法恢复。请输入登录密码确认。',
                  style: TextStyle(height: 1.4),
                ),
                const SizedBox(height: 12),
                AppTextField(
                  controller: passwordCtrl,
                  label: '登录密码',
                  obscureText: true,
                  errorText: error.isEmpty ? null : error,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: submitting ? null : () => Get.back(result: false),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: submitting
                    ? null
                    : () async {
                        final pwd = passwordCtrl.text.trim();
                        if (pwd.length < 6) {
                          setLocal(() => error = '请输入至少 6 位密码');
                          return;
                        }
                        setLocal(() {
                          submitting = true;
                          error = '';
                        });
                        final ok = await _user.deleteAccount(pwd);
                        if (!context.mounted) return;
                        if (ok) {
                          Get.back(result: true);
                        } else {
                          setLocal(() {
                            submitting = false;
                            error = '密码不正确，或暂时无法注销';
                          });
                        }
                      },
                child: const Text('确认注销', style: TextStyle(color: Colors.red)),
              ),
            ],
          );
        },
      ),
      barrierDismissible: false,
    );
    passwordCtrl.dispose();
    if (confirmed == true) {
      Get.offAllNamed('/login');
      Get.snackbar('已注销', '账号和相关数据已删除', snackPosition: SnackPosition.BOTTOM);
    }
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
