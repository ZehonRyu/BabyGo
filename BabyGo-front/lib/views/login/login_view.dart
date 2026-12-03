import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/app_text_field.dart';
import 'package:babygo_front/widgets/kid_decor.dart';

class LoginView extends StatefulWidget {
  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final UserController _userController = Get.find();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nicknameController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isLogin = true;
  bool _submitting = false;
  String? _phoneError;
  String? _passwordError;
  String? _nicknameError;

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    _nicknameController.dispose();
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
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => _handleSubmit(),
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
                                TextButton(
                                  onPressed: _submitting
                                      ? null
                                      : () => setState(() {
                                            _isLogin = !_isLogin;
                                            _phoneError = _passwordError =
                                                _nicknameError = null;
                                          }),
                                  child: Text(
                                    _isLogin ? '还没有账号？立即注册 →' : '已有账号？立即登录 →',
                                    style: const TextStyle(
                                        color: AppTokens.primary,
                                        fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // 矮屏优先保证表单完整可见，测试账号入口让位隐藏
                        if (!compact) ...[
                          const SizedBox(height: 18),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 10,
                            children: [
                              _demoChip('测试家庭', '13900001111',
                                  Icons.science_rounded),
                              _demoChip('家长体验', '13800138001',
                                  Icons.family_restroom_rounded),
                              _demoChip('管理员体验', '18900000000',
                                  Icons.admin_panel_settings_rounded),
                            ],
                          ),
                        ],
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

  Widget _demoChip(String label, String phone, IconData icon) {
    return GestureDetector(
      onTap: () {
        if (!_isLogin) {
          setState(() => _isLogin = true);
        }
        _phoneController.text = phone;
        _passwordController.text = '123456';
        setState(() {
          _phoneError = _passwordError = null;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.16),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withOpacity(0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 6),
            Text('$label · 点击填入',
                style: const TextStyle(fontSize: 12, color: Colors.white)),
          ],
        ),
      ),
    );
  }

  Future<void> _handleSubmit() async {
    final phone = _phoneController.text.trim();
    final password = _passwordController.text.trim();
    final nickname = _nicknameController.text.trim();

    setState(() {
      _phoneError = phone.length == 11 ? null : '请输入 11 位手机号';
      _passwordError = password.length >= 6 ? null : '密码至少 6 位';
      _nicknameError = (!_isLogin && nickname.isEmpty) ? '请输入昵称' : null;
    });
    if (_phoneError != null || _passwordError != null || _nicknameError != null)
      return;

    setState(() => _submitting = true);
    try {
      final success = _isLogin
          ? await _userController.login(phone, password)
          : await _userController.register(phone, password, nickname);
      if (success) {
        Get.offAllNamed('/role/select');
      } else {
        Get.snackbar('错误', _isLogin ? '登录失败，请检查手机号或密码' : '注册失败',
            snackPosition: SnackPosition.BOTTOM);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}
