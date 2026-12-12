import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/config/app_config.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/services/server_discovery.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/utils/storage_util.dart';
import 'package:babygo_front/widgets/app_text_field.dart';
import 'package:babygo_front/widgets/kid_decor.dart';

class LoginView extends StatefulWidget {
  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final UserController _userController = Get.find();
  final StorageUtil _storage = StorageUtil();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();
  final _nicknameController = TextEditingController();
  final _apiController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isLogin = true;
  bool _submitting = false;
  bool _discovering = false;
  bool _serverExpanded = false;
  String? _phoneError;
  String? _passwordError;
  String? _codeError;
  String? _nicknameError;
  Timer? _codeTimer;
  int _countdown = 0;
  bool _sendingCode = false;

  @override
  void initState() {
    super.initState();
    _apiController.text = AppConfig.apiBaseUrl;
  }

  @override
  void dispose() {
    _codeTimer?.cancel();
    _phoneController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    _nicknameController.dispose();
    _apiController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: KidBackdrop(
        colors: const [AppTokens.skyTop, AppTokens.skyBottom],
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // 一屏放下就不给滚：矮屏或键盘弹起时才允许轻微滚动
              final kb = MediaQuery.of(context).viewInsets.bottom;
              // 用「屏幕高度」判断紧凑模式，而不是当前可用高度：
              // 否则键盘一弹内容整体缩小，看着就是「跳了两次」。
              final compact = MediaQuery.sizeOf(context).height < 720;
              return SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight,
                  ),
                  child: Align(
                    alignment:
                        kb > 0 ? Alignment.topCenter : Alignment.center,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: compact ? 10 : 18,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: compact ? 112 : 148,
                              height: compact ? 112 : 148,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withOpacity(0.16),
                              ),
                            ),
                            Container(
                              width: compact ? 78 : 100,
                              height: compact ? 78 : 100,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(28),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 18,
                                    offset: Offset(0, 8),
                                  ),
                                ],
                              ),
                              padding: const EdgeInsets.all(8),
                              child: Image.asset(
                                'assets/images/mascot.png',
                                fit: BoxFit.contain,
                              ),
                            ),
                            Positioned(
                              left: 14,
                              top: 14,
                              child: Icon(Icons.auto_awesome_rounded,
                                  size: 22,
                                  color: Colors.white.withOpacity(0.85)),
                            ),
                            Positioned(
                              right: 18,
                              bottom: 16,
                              child: Icon(Icons.star_rounded,
                                  size: 18,
                                  color: AppTokens.star.withOpacity(0.9)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '小成长星',
                          style: TextStyle(
                            fontSize: compact ? 28 : 34,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: 2,
                            shadows: const [
                              Shadow(
                                  color: Colors.black12,
                                  blurRadius: 12,
                                  offset: Offset(0, 6))
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _isLogin ? '每天进步一点点，星星越来越亮 ✨' : '创建家庭账号，一起开启成长冒险',
                          style: const TextStyle(
                              fontSize: 14, color: Colors.white),
                          textAlign: TextAlign.center,
                        ),
                        SizedBox(height: compact ? 14 : 24),
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(26),
                            boxShadow: [
                              BoxShadow(
                                color: AppTokens.primaryDark.withOpacity(0.18),
                                blurRadius: 30,
                                offset: const Offset(0, 16),
                              ),
                            ],
                          ),
                          padding: EdgeInsets.fromLTRB(
                            22,
                            compact ? 16 : 22,
                            22,
                            compact ? 12 : 18,
                          ),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          colors: [
                                            AppTokens.kidPrimary,
                                            AppTokens.accent
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(13),
                                      ),
                                      child: const Icon(
                                          Icons.rocket_launch_rounded,
                                          color: Colors.white,
                                          size: 22),
                                    ),
                                    const SizedBox(width: 12),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _isLogin ? '欢迎回来' : '加入小成长星',
                                          style: const TextStyle(
                                            fontSize: 21,
                                            fontWeight: FontWeight.w800,
                                            color: AppTokens.textPrimary,
                                          ),
                                        ),
                                        Text(
                                          _isLogin
                                              ? '登录后开始今天的挑战'
                                              : '填一点信息就可以出发啦',
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: AppTokens.textSecondary),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 22),
                                if (!_isLogin) ...[
                                  AppTextField(
                                    key: const ValueKey('nickname'),
                                    controller: _nicknameController,
                                    label: '昵称',
                                    hint: '怎么称呼你',
                                    prefixIcon: Icons.person_outline,
                                    errorText: _nicknameError,
                                    textInputAction: TextInputAction.next,
                                  ),
                                  const SizedBox(height: 14),
                                ],
                                AppTextField(
                                  key: const ValueKey('phone'),
                                  controller: _phoneController,
                                  label: '手机号',
                                  hint: '11 位手机号',
                                  prefixIcon: Icons.phone_iphone,
                                  keyboardType: TextInputType.phone,
                                  errorText: _phoneError,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(11),
                                  ],
                                  textInputAction: TextInputAction.next,
                                ),
                                const SizedBox(height: 14),
                                AppTextField(
                                  key: const ValueKey('password'),
                                  controller: _passwordController,
                                  label: '密码',
                                  hint: '至少 6 位',
                                  prefixIcon: Icons.lock_outline,
                                  obscureText: true,
                                  errorText: _passwordError,
                                  textInputAction: TextInputAction.next,
                                ),
                                const SizedBox(height: 14),
                                AppTextField(
                                  key: const ValueKey('code'),
                                  controller: _codeController,
                                  label: '短信验证码',
                                  hint: '6 位数字',
                                  prefixIcon: Icons.verified_user_outlined,
                                  keyboardType: TextInputType.number,
                                  errorText: _codeError,
                                  helperText: '测试阶段固定验证码：123456',
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(6),
                                  ],
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => _handleSubmit(),
                                  suffix: _codeCountdownButton(),
                                ),
                                const SizedBox(height: 22),
                                SizedBox(
                                  width: double.infinity,
                                  height: 54,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [
                                          AppTokens.primary,
                                          AppTokens.skyBottom
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(
                                          AppTokens.radiusLg),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppTokens.primary
                                              .withOpacity(0.32),
                                          blurRadius: 18,
                                          offset: const Offset(0, 8),
                                        ),
                                      ],
                                    ),
                                    child: ElevatedButton(
                                      onPressed:
                                          _submitting ? null : _handleSubmit,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.transparent,
                                        shadowColor: Colors.transparent,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                              AppTokens.radiusLg),
                                        ),
                                        textStyle: const TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w800),
                                      ),
                                      child: _submitting
                                          ? const SizedBox(
                                              width: 22,
                                              height: 22,
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: Colors.white),
                                            )
                                          : Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(_isLogin
                                                    ? Icons.login_rounded
                                                    : Icons.person_add_rounded),
                                                const SizedBox(width: 8),
                                                Text(_isLogin ? '出发！' : '创建账号'),
                                              ],
                                            ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                TextButton.icon(
                                  onPressed: () => setState(() =>
                                      _serverExpanded = !_serverExpanded),
                                  icon: Icon(
                                    Icons.dns_outlined,
                                    size: 15,
                                    color: AppTokens.textSecondary,
                                  ),
                                  label: Text(
                                    _serverExpanded ? '收起服务器设置' : '连不上服务器？点这里',
                                    style: const TextStyle(
                                        fontSize: 12,
                                        color: AppTokens.textSecondary),
                                  ),
                                ),
                                if (_serverExpanded) ...[
                                  AppTextField(
                                    key: const ValueKey('api'),
                                    controller: _apiController,
                                    label: '服务器地址',
                                    hint: '例如 http://192.168.1.8:8000/api',
                                    prefixIcon: Icons.cloud_outlined,
                                    keyboardType: TextInputType.url,
                                    textInputAction: TextInputAction.done,
                                    onSubmitted: (_) => _saveApi(),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      SizedBox(
                                        width: 118,
                                        height: 44,
                                        child: OutlinedButton.icon(
                                          onPressed: _discovering ? null : _discover,
                                          icon: _discovering
                                              ? const SizedBox(
                                                  width: 14,
                                                  height: 14,
                                                  child: CircularProgressIndicator(
                                                      strokeWidth: 2))
                                              : const Icon(Icons.search, size: 16),
                                          label: Text(_discovering ? '搜索中' : '自动搜索'),
                                        ),
                                      ),
                                      const Spacer(),
                                      SizedBox(
                                        width: 118,
                                        height: 44,
                                        child: FilledButton.tonal(
                                          onPressed: _saveApi,
                                          child: const Text('保存地址'),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '局域网部署填电脑 IP；保存后直接重试登录即可。',
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: AppTokens.textSecondary),
                                  ),
                                ],
                                TextButton(
                                  onPressed: _submitting
                                      ? null
                                      : () => setState(() {
                                            _isLogin = !_isLogin;
                                            _phoneError = _passwordError =
                                                _codeError = _nicknameError = null;
                                          }),
                                  child: Text(
                                    _isLogin ? '还没有账号？立即注册 →' : '已有账号？立即登录 →',
                                    style: const TextStyle(
                                        color: AppTokens.primary,
                                        fontWeight: FontWeight.w600),
                                  ),
                                ),
                                // 孩子那台手机不注册、不登录：家长给一串 6 位码就够了
                                TextButton(
                                  onPressed: _submitting
                                      ? null
                                      : () => Get.toNamed('/join'),
                                  child: const Text(
                                    '这台手机给孩子用 →',
                                    style: TextStyle(
                                        fontSize: 12.5,
                                        color: AppTokens.textSecondary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _codeCountdownButton() {
    if (_countdown > 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text('${_countdown}s 后重发',
            style: const TextStyle(fontSize: 13, color: AppTokens.textSecondary)),
      );
    }
    return TextButton(
      onPressed: (_sendingCode || _submitting) ? null : _sendCode,
      child: Text(_sendingCode ? '发送中' : '获取验证码',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
    );
  }

  void _startCountdown(int seconds) {
    _codeTimer?.cancel();
    setState(() => _countdown = seconds);
    _codeTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _countdown -= 1;
        if (_countdown <= 0) {
          _countdown = 0;
          timer.cancel();
        }
      });
    });
  }

  Future<void> _sendCode() async {
    final phone = _phoneController.text.trim();
    if (phone.length != 11) {
      setState(() => _phoneError = '请输入 11 位手机号');
      return;
    }
    setState(() {
      _sendingCode = true;
      _phoneError = null;
    });
    try {
      final data = await Get.find<ApiService>()
          .sendSmsCode(phone, purpose: _isLogin ? 'login' : 'register');
      final interval = data['interval'] is num ? (data['interval'] as num).toInt() : 60;
      _startCountdown(interval);
      final devCode = data['dev_code']?.toString() ?? '';
      Get.snackbar(
        '验证码已发送',
        devCode.isNotEmpty ? '测试环境验证码：$devCode' : '请查看手机短信',
        snackPosition: SnackPosition.BOTTOM,
      );
    } catch (e) {
      setState(() => _phoneError = ApiService.serverMessage(e) ?? '验证码发送失败，请稍后再试');
    } finally {
      if (mounted) setState(() => _sendingCode = false);
    }
  }

  Future<void> _handleSubmit() async {
    final phone = _phoneController.text.trim();
    final password = _passwordController.text.trim();
    final code = _codeController.text.trim();
    final nickname = _nicknameController.text.trim();

    setState(() {
      _phoneError = phone.length == 11 ? null : '请输入 11 位手机号';
      _passwordError = password.length >= 6 ? null : '密码至少 6 位';
      _codeError = code.length >= 4 ? null : '请输入短信验证码';
      _nicknameError = (!_isLogin && nickname.isEmpty) ? '请输入昵称' : null;
    });
    if (_phoneError != null ||
        _passwordError != null ||
        _codeError != null ||
        _nicknameError != null) return;

    setState(() => _submitting = true);
    try {
      final success = _isLogin
          ? await _userController.login(phone, password, code)
          : await _userController.register(phone, password, nickname, code);
      if (success) {
        // 仅被监督账号（孩子自己的手机号）登录后直接进孩子端
        Get.offAllNamed(_userController.landingRoute);
      } else {
        // 连不上服务器时把地址入口自动展开，避免用户被困在登录页。
        if (mounted && !_serverExpanded) {
          setState(() => _serverExpanded = true);
        }
        Get.snackbar(
          '提示',
          _userController.lastError ??
              (_isLogin ? '登录失败，请检查手机号密码或服务器地址' : '注册失败，请检查服务器地址'),
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 3),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _discover() async {
    setState(() => _discovering = true);
    final result = await ServerDiscovery.diagnose();
    if (!mounted) return;
    setState(() => _discovering = false);
    final api = result.api;
    if (api == null || api.isEmpty) {
      // 展示可复制的诊断报告，方便真机排查广播是否被路由器/AP 隔离。
      Get.dialog(
        AlertDialog(
          title: const Text('没找到服务器'),
          content: SingleChildScrollView(
            child: SelectableText(
              '${result.report}\n\n请确认：后端已启动、手机与电脑在同一 Wi-Fi、路由器未开启 AP 隔离。\n若广播不通，可在上方手动输入电脑的 IP 地址。',
              style: const TextStyle(fontSize: 13),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Get.back(), child: const Text('知道了')),
          ],
        ),
      );
      return;
    }
    _apiController.text = api;
    _storage.saveApiBaseUrlOverride(api);
    Get.snackbar('已找到服务器', api, snackPosition: SnackPosition.BOTTOM);
  }

  void _saveApi() {
    final url = _apiController.text.trim().replaceAll(RegExp(r'/+$'), '');
    if (url.isEmpty || !url.startsWith('http')) {
      Get.snackbar('提示', '请输入有效的 http(s) 地址', snackPosition: SnackPosition.BOTTOM);
      return;
    }
    final normalized = url.endsWith('/api') ? url : '$url/api';
    _storage.saveApiBaseUrlOverride(normalized);
    Get.snackbar('已保存', '现在可以重试登录', snackPosition: SnackPosition.BOTTOM);
  }
}
