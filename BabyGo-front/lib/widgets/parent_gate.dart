import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/widgets/app_text_field.dart';

/// 家长门禁：儿童端退出 / 敏感操作需验证家长密码。
class ParentGate {
  static Future<bool> challenge({
    String title = '需要家长确认',
    String message = '请输入家长账号密码后继续',
    bool exchangeToParent = false,
  }) async {
    final passwordController = TextEditingController();
    var submitting = false;
    var error = '';

    final ok = await Get.dialog<bool>(
      StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: Text(title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message, style: TextStyle(color: Colors.grey.shade700, height: 1.4)),
                const SizedBox(height: 16),
                AppTextField(
                  controller: passwordController,
                  label: '家长密码',
                  hint: '请输入登录密码',
                  prefixIcon: Icons.lock_outline,
                  obscureText: true,
                  textInputAction: TextInputAction.done,
                  errorText: error.isEmpty ? null : error,
                  autofocus: true,
                  onSubmitted: (_) async {
                    if (submitting) return;
                    setState(() {
                      submitting = true;
                      error = '';
                    });
                    final passed = await _verify(passwordController.text, exchangeToParent: exchangeToParent);
                    if (!context.mounted) return;
                    if (passed) {
                      Get.back(result: true);
                    } else {
                      setState(() {
                        submitting = false;
                        error = '密码不正确';
                      });
                    }
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: submitting ? null : () => Get.back(result: false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: submitting
                    ? null
                    : () async {
                        setState(() {
                          submitting = true;
                          error = '';
                        });
                        final passed = await _verify(passwordController.text, exchangeToParent: exchangeToParent);
                        if (!context.mounted) return;
                        if (passed) {
                          Get.back(result: true);
                        } else {
                          setState(() {
                            submitting = false;
                            error = '密码不正确';
                          });
                        }
                      },
                child: submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('确认'),
              ),
            ],
          );
        },
      ),
      barrierDismissible: false,
    );

    passwordController.dispose();
    return ok == true;
  }

  static Future<bool> _verify(String password, {bool exchangeToParent = false}) async {
    final pwd = password.trim();
    if (pwd.length < 6) return false;
    try {
      if (exchangeToParent) {
        return await Get.find<UserController>().exitKidSession(pwd);
      }
      final api = Get.find<ApiService>();
      return await api.verifyPassword(pwd);
    } catch (_) {
      return false;
    }
  }
}
