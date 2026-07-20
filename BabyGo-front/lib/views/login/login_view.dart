import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/widgets/app_text_field.dart';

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
      backgroundColor: const Color(0xFF5B6CFF),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              children: [
                Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 18, offset: Offset(0, 8)),
                    ],
                  ),
                  padding: const EdgeInsets.all(8),
                  child: Image.asset('assets/images/mascot.png', fit: BoxFit.contain),
                ),
                const SizedBox(height: 20),
                const Text(
                  '小成长星',
                  style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                const SizedBox(height: 6),
                Text(
                  _isLogin ? '家长登录后开启亲子打卡' : '创建家庭账号，一起成长',
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 28),
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          Text(
                            _isLogin ? '欢迎回来' : '注册账号',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey.shade800,
                            ),
                          ),
                          const SizedBox(height: 20),
                          if (!_isLogin) ...[
                            AppTextField(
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
                          ElevatedButton(
                            onPressed: _submitting ? null : _handleSubmit,
                            child: _submitting
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : Text(_isLogin ? '登录' : '注册'),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _submitting
                                ? null
                                : () => setState(() {
                                      _isLogin = !_isLogin;
                                      _phoneError = _passwordError = _nicknameError = null;
                                    }),
                            child: Text(_isLogin ? '还没有账号？立即注册' : '已有账号？立即登录'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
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
    if (_phoneError != null || _passwordError != null || _nicknameError != null) return;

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
