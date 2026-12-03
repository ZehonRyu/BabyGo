import 'package:flutter/material.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/app_back_button.dart';

/// 上架前的可进入占位页。文案诚实标明尚未完成法律审阅，不冒充正式政策。
class LegalView extends StatelessWidget {
  final String kind; // privacy | agreement

  const LegalView({super.key, required this.kind});

  bool get _isPrivacy => kind == 'privacy';

  @override
  Widget build(BuildContext context) {
    final title = _isPrivacy ? '隐私政策' : '用户协议';
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(title),
        backgroundColor: AppTokens.primary,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF6E5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              '这是上架前的占位说明，不是经过法律审阅的正式文本。正式版本将在上架前由运营/法务补充。',
              style: TextStyle(fontSize: 13, height: 1.5, color: Color(0xFF8A5A00)),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            _isPrivacy ? '我们会如何使用信息（待完善）' : '使用本应用的基本约定（待完善）',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppTokens.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _isPrivacy
                ? '小成长星用于家庭习惯打卡与成长激励。账号通常由家长注册，儿童在同一家庭账号下使用儿童模式。\n\n'
                    '当前版本可能收集：登录手机号、昵称与头像、儿童档案、打卡文字与可选图片、专注计时记录、奖励兑换记录，以及语音助手解析所需的那一句指令（指令在服务端解析，模型密钥不放在客户端）。\n\n'
                    '图片在未配置对象存储时，只会保存到服务器本地预览目录，不能视为生产级存储与备份。\n\n'
                    'TODO：补充信息收集范围、保存期限、共享与披露规则、未成年人保护、以及如何行使查阅/更正/删除权利的正式条款。'
                : '使用小成长星即表示你理解：本应用面向家庭内的习惯监督与激励，儿童模式不能自行调整星星，离开儿童模式或进行注销等敏感操作需要家长密码。\n\n'
                    '请勿把测试账号、示例文案或未审核的政策文本当作对外发布版本。\n\n'
                    'TODO：补充服务内容、账号责任、积分规则说明、禁止行为、免责条款、协议变更与适用法律等正式条款。',
            style: const TextStyle(
              fontSize: 14.5,
              height: 1.65,
              color: AppTokens.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
