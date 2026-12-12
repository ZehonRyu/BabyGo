import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/services/bond_service.dart';
import 'package:babygo_front/theme/app_theme.dart';

/// 「输一串 6 位码」——孩子这台手机唯一的入口。
///
/// 一串码只有两种可能：家长生成的设备码（激活这台手机，直接进小孩视图），
/// 或者家长发来的家庭邀请码。用户不需要分清楚，输入框只有一个。
class JoinView extends StatefulWidget {
  const JoinView({super.key});

  @override
  State<JoinView> createState() => _JoinViewState();
}

class _JoinViewState extends State<JoinView> {
  final BondService _bond = Get.find();
  final UserController _user = Get.find();
  final TextEditingController _ctrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _ctrl.text.trim().toUpperCase();
    if (code.length != 6) {
      setState(() => _error = '6 位码，看一下家长给你的那串');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    // 先当设备码：孩子这台手机不需要有账号，也能进小孩视图
    try {
      final data = await _bond.activateDevice(code);
      _user.applyAuthPayload(data);
      setState(() => _busy = false);
      Get.offAllNamed('/kid/home');
      return;
    } catch (_) {
      // 不是设备码，再当家庭邀请码试一次
    }
    try {
      final data = await _bond.joinByCode(code);
      _user.applyAuthPayload(data);
      setState(() => _busy = false);
      Get.offAllNamed(data['session_role'] == 'kid' ? '/kid/home' : '/bond');
      return;
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '这串码不对，或者已经用过了。让家长重新生成一个。';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = _user.token.value.isNotEmpty;
    return Scaffold(
      backgroundColor: AppTokens.softBg,
      appBar: AppBar(
        title: const Text('加入'),
        backgroundColor: AppTokens.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (loggedIn)
            TextButton(
              onPressed: () {
                _user.logout();
                Get.offAllNamed('/login');
              },
              child: const Text('换个账号', style: TextStyle(color: Colors.white)),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
        children: [
          const Icon(Icons.tag_rounded, size: 56, color: AppTokens.primary),
          const SizedBox(height: 18),
          const Text('输入家长给你的 6 位码',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          const Text('这一步只有一次。输完这台手机就归你用，不用注册，也不用知道家长的密码。',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13, color: AppTokens.textSecondary, height: 1.6)),
          const SizedBox(height: 28),
          TextField(
            controller: _ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            textAlign: TextAlign.center,
            maxLength: 6,
            style: const TextStyle(
                fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: 8),
            decoration: const InputDecoration(
              counterText: '',
              hintText: '••••••',
              hintStyle: TextStyle(letterSpacing: 8, color: Color(0xFFCBD2E0)),
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _busy ? null : _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12.5, color: AppTokens.danger)),
          ],
          const SizedBox(height: 20),
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 20, height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('进去'),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            '这台手机只会看到小孩视图：打卡、专注、攒星星。家长看不到你用了哪些应用，只看约定有没有做到。',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: AppTokens.textSecondary, height: 1.6),
          ),
        ],
      ),
    );
  }
}
