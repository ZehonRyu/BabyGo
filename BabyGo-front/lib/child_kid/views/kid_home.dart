import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/controllers/tomato_controller.dart';
import 'package:babygo_front/controllers/task_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/utils/date_util.dart';
import 'package:babygo_front/utils/storage_util.dart';
import 'package:babygo_front/widgets/parent_gate.dart';
import 'package:babygo_front/widgets/game_widgets.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/kid_decor.dart';
import 'package:babygo_front/widgets/voice_assistant.dart';

class KidHomeView extends StatefulWidget {
  @override
  _KidHomeViewState createState() => _KidHomeViewState();
}

class _KidHomeViewState extends State<KidHomeView> {
  final ChildController _childController = Get.find();
  final UserController _userController = Get.find();
  final TomatoController _tomatoController = Get.find();
  final TaskController _taskController = Get.find();
  final ApiService _apiService = Get.find();
  late Worker _checkRecordsWorker;

  int todayCheckCount = 0;
  int consecutiveDays = 0;
  Map<String, dynamic>? _todayPlan;

  @override
  void initState() {
    super.initState();
    _loadTodayStats();
    // 从打卡页返回后同步刷新今日统计，避免首页数字停留在旧值。
    _checkRecordsWorker = ever(_taskController.checkRecords, (_) {
      _loadTodayStats();
    });
  }

  @override
  void dispose() {
    _checkRecordsWorker.dispose();
    super.dispose();
  }

  Future<void> _loadTodayStats() async {
    final child = _childController.selectedChild.value.isNotEmpty
        ? _childController.selectedChild.value
        : (_childController.children.isNotEmpty
            ? _childController.children[0]
            : null);

    if (child != null && child['id'] != null) {
      try {
        final stats = await _apiService.getTodayCheckStats(child['id']);
        final plan = await _apiService.getTodayPlan(child['id']);
        setState(() {
          todayCheckCount = stats['today_count'] ?? 0;
          consecutiveDays = stats['consecutive_days'] ?? 0;
          _todayPlan = plan;
        });
      } catch (e) {
        print('Load today stats error: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _showExitDialog(context);
      },
      child: Scaffold(
        backgroundColor: AppTokens.kidBg,
        appBar: AppBar(
          title: const Text(
            '小成长星',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 20,
              letterSpacing: 2,
            ),
          ),
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
          ),
          flexibleSpace: ClipRRect(
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFFB74D), Color(0xFFFF8A65)],
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: 54,
                    top: 6,
                    child: Icon(Icons.cloud_rounded,
                        size: 34, color: Colors.white.withOpacity(0.28)),
                  ),
                  Positioned(
                    left: 70,
                    bottom: 0,
                    child: Icon(Icons.auto_awesome_rounded,
                        size: 16, color: Colors.white.withOpacity(0.5)),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            IconButton(
              tooltip: '家长解锁退出',
              icon: const Icon(Icons.lock_outline),
              onPressed: () => _showExitDialog(context),
            ),
          ],
        ),
        body: KidBackdrop(
          colors: const [Color(0xFFFFF0D6), AppTokens.kidBg],
          kidMode: true,
          child: SingleChildScrollView(
            child: Column(
              children: [
                _buildHeader(),
                _buildScoreBoard(),
                _buildVoiceEntry(),
                _buildTodayGoal(),
                _buildTomatoStatus(),
                _buildMenu(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVoiceEntry() {
    final child = _childController.selectedChild.value;
    final childId = child.isNotEmpty ? (child['id'] as num?)?.toInt() : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: PressableCard(
        radius: 24,
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        colors: const [Colors.white, Colors.white],
        onTap: () async {
          final applied = await openVoiceAssistant(
            kidMode: true,
            childId: childId,
          );
          if (applied == true) _refreshAfterVoice();
        },
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFFB74D), Color(0xFFF5576C)],
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: AppTokens.kidPink.withOpacity(0.28),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: const Icon(Icons.mic_rounded, color: Colors.white, size: 25),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '跟小星说句话',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: AppTokens.textPrimary,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    '说「我作业写完啦」，我帮你记星星',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppTokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: Color(0xFFB9BECB), size: 22),
          ],
        ),
      ),
    );
  }

  void _refreshAfterVoice() {
    _loadTodayStats();
    _childController.fetchChildren();
  }

  Widget _buildTodayGoal() {
    if (_todayPlan == null) return SizedBox.shrink();
    final habit = _todayPlan!['habit'] as Map? ?? {};
    final encouragement = habit['encouragement']?.toString() ?? '';
    final tip = (encouragement.isNotEmpty && !_looksBroken(encouragement))
        ? encouragement
        : '今天也要加油哦！';
    final goal = (_todayPlan!['daily_goal'] ?? 3) as int;
    final progress = (_todayPlan!['goal_progress'] ?? 0) as int;
    final reached = _todayPlan!['goal_reached'] == true;
    final next = _todayPlan!['next_reward'] as Map?;
    final announcement = _todayPlan!['announcement']?.toString() ?? '';

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          if (announcement.isNotEmpty)
            Container(
              width: double.infinity,
              margin: EdgeInsets.only(bottom: 10),
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Color(0xFFFFF3E0),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('📢 $announcement',
                  style: TextStyle(color: AppTokens.kidPrimaryDark)),
            ),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: const Color(0xFFFFE1B3), width: 2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14E65100),
                  blurRadius: 20,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: AppTokens.kidPink.withOpacity(0.14),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.favorite_rounded,
                          color: AppTokens.kidPink, size: 16),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        tip,
                        style: const TextStyle(
                          fontSize: 14.5,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF5A4632),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Text(
                      reached ? '🎉 今日目标完成！' : '今日小目标',
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF5A4632),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 11, vertical: 5),
                      decoration: BoxDecoration(
                        color: reached
                            ? AppTokens.kidGreen.withOpacity(0.16)
                            : const Color(0xFFFFF2DA),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '$progress / $goal',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: reached
                              ? const Color(0xFF1B9A54)
                              : const Color(0xFFC97A00),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                StarProgress(
                  progress: goal == 0 ? 0 : (progress / goal).clamp(0.0, 1.0),
                  starCount: 5,
                  size: 30,
                ),
                if (next != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F6FF),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.redeem_rounded,
                                size: 15, color: AppTokens.kidBlue),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                next['remain'] == 0
                                    ? '已够兑换「${next['name']}」啦，去申请吧！'
                                    : '再攒 ${next['remain']} 星可兑换「${next['name']}」',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF3B5BA5),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: ((next['progress'] as num?) ?? 0)
                                .toDouble()
                                .clamp(0.0, 1.0),
                            minHeight: 9,
                            backgroundColor: const Color(0xFFE3EAF8),
                            valueColor:
                                const AlwaysStoppedAnimation(AppTokens.kidBlue),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: 8),
        ],
      ),
    );
  }

  bool _looksBroken(String s) {
    final q = '?'.allMatches(s).length;
    if (q >= 3) return true;
    if (s.contains('\uFFFD')) return true;
    // 纯 ASCII 却带问号，基本是乱码落库
    final onlyAscii = s.codeUnits.every((c) => c < 128);
    return onlyAscii && s.contains('?');
  }

  Widget _buildHeader() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFC46B), Color(0xFFFF8FA3)],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Stack(
        children: [
          Positioned(
            left: -14,
            top: 46,
            child: Icon(Icons.cloud_rounded,
                size: 72, color: Colors.white.withOpacity(0.22)),
          ),
          Positioned(
            right: -10,
            bottom: 4,
            child: Icon(Icons.cloud_rounded,
                size: 56, color: Colors.white.withOpacity(0.18)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 26),
            child: Obx(() {
              final child = _childController.selectedChild.value.isNotEmpty
                  ? _childController.selectedChild.value
                  : (_childController.children.isNotEmpty
                      ? _childController.children[0]
                      : {'name': '宝贝'});
              final tipRaw = _todayPlan?['habit']?['encouragement']?.toString();
              final tip =
                  (tipRaw != null && tipRaw.isNotEmpty && !_looksBroken(tipRaw))
                      ? tipRaw
                      : '今天也要加油哦！';
              final score = ((child['available_score'] ?? 0) as num).toInt();
              return Row(
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.white.withOpacity(0.5),
                          blurRadius: 0,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFFFF3D6), Color(0xFFFFE0B2)],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.child_care,
                          size: 34,
                          color: Color(0xFFF5A623),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '你好，${child['name']}!',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            shadows: [
                              Shadow(
                                color: Color(0x33FF6F00),
                                offset: Offset(0, 1.5),
                                blurRadius: 2,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.26),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.wb_sunny_rounded,
                                  size: 13, color: Colors.white),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  tip,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 8, top: 6, right: 2),
                    child: LevelBadge(score: score),
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildScoreBoard() {
    return Padding(
      padding: const EdgeInsets.all(AppTokens.spaceMd),
      child: Card(
        elevation: 6,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusLg)),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.spaceLg),
          child: Column(
            children: [
              const Text(
                '我的小星星',
                style: TextStyle(fontSize: 16, color: AppTokens.textSecondary),
              ),
              const SizedBox(height: 10),
              Obx(() {
                final child = _childController.selectedChild.value.isNotEmpty
                    ? _childController.selectedChild.value
                    : (_childController.children.isNotEmpty
                        ? _childController.children[0]
                        : {'available_score': 0});
                final score = ((child['available_score'] ?? 0) as num).toInt();
                return TweenAnimationBuilder<int>(
                  tween: IntTween(begin: 0, end: score),
                  duration: AppTokens.durationNormal,
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) {
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.star_rounded,
                            size: 34, color: AppTokens.star),
                        const SizedBox(width: 10),
                        Text(
                          '$value',
                          style: const TextStyle(
                            fontSize: 52,
                            fontWeight: FontWeight.bold,
                            color: AppTokens.kidPrimary,
                          ),
                        ),
                      ],
                    );
                  },
                );
              }),
              const SizedBox(height: 10),
              const Text(
                '继续努力，兑换更多奖励！',
                style: TextStyle(fontSize: 14, color: AppTokens.textSecondary),
              ),
              const SizedBox(height: AppTokens.spaceLg),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _statItem('今日打卡', '$todayCheckCount',
                      Icons.check_circle_rounded, AppTokens.primary),
                  _statItem(
                      '专注时长', '0分钟', Icons.timer_rounded, AppTokens.kidPink),
                  _statItem(
                      '连续天数',
                      '${consecutiveDays}天',
                      Icons.local_fire_department_rounded,
                      AppTokens.kidPrimaryLight),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showExitDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('离开儿童模式'),
          content: const Text('退出需要家长确认，避免孩子误操作。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('继续玩'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await _exitKidMode(fullLogout: false);
              },
              child: const Text('回到角色选择'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await _exitKidMode(fullLogout: true);
              },
              child: const Text('退出登录', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
  }

  Future<void> _exitKidMode({required bool fullLogout}) async {
    final storage = StorageUtil();
    if (storage.getKidExitLockEnabled()) {
      final ok = await ParentGate.challenge(
        title: fullLogout ? '确认退出登录' : '回到家长控制',
        message: fullLogout ? '请输入家长密码以退出账号' : '请输入家长密码以离开儿童模式',
        exchangeToParent: !fullLogout,
      );
      if (!ok) {
        Get.snackbar('未通过', '需要正确的家长密码', snackPosition: SnackPosition.BOTTOM);
        return;
      }
    }
    if (fullLogout) {
      _userController.logout();
      Get.offAllNamed('/login');
    } else {
      _userController.setRole('');
      storage.saveCurrentChild(null);
      Get.offAllNamed('/role/select');
    }
  }

  Widget _statItem(String label, String value, IconData icon, Color color) {
    return Column(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
          child: Center(child: Icon(icon, size: 20, color: color)),
        ),
        const SizedBox(height: AppTokens.spaceSm),
        Text(value,
            style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppTokens.textPrimary)),
        Text(label,
            style:
                const TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
      ],
    );
  }

  Widget _buildTomatoStatus() {
    return Obx(() {
      if (_tomatoController.isRunning.value) {
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Card(
            elevation: 4,
            color: Color(0xFFffecd2),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: AppTokens.kidPink,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        DateUtil.formatTime(
                            _tomatoController.remainingSeconds.value),
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.white),
                      ),
                    ),
                  ),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('正在专注中...',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold)),
                        Text('保持专注，不要分心哦！',
                            style: TextStyle(
                                fontSize: 14, color: Colors.grey[600])),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    onPressed: () => Get.toNamed('/kid/tomato'),
                    style:
                        ElevatedButton.styleFrom(backgroundColor: AppTokens.kidPink),
                    child: Text('继续专注', style: TextStyle(color: Colors.white)),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return SizedBox.shrink();
    });
  }

  Widget _buildMenu() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 0.98,
          crossAxisSpacing: 13,
          mainAxisSpacing: 13,
        ),
        itemCount: _menuItems.length,
        itemBuilder: (context, index) {
          final item = _menuItems[index];
          final color = item['color'] as Color;
          return PressableCard(
            onTap: () => Get.toNamed(item['route']),
            colors: [color, Color.lerp(color, Colors.white, 0.28)!],
            radius: 26,
            padding: const EdgeInsets.all(16),
            child: Stack(
              children: [
                Positioned(
                  right: -14,
                  bottom: -18,
                  child: Icon(
                    item['icon'] as IconData,
                    size: 78,
                    color: Colors.white.withOpacity(0.14),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.08),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Icon(
                          item['icon'] as IconData,
                          size: 30,
                          color: color,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      item['label'] as String,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item['subtitle'] as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withOpacity(0.9),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  final List<Map<String, dynamic>> _menuItems = [
    {
      'icon': Icons.check_circle_rounded,
      'label': '日常打卡',
      'subtitle': '记录今天做到了什么',
      'route': '/kid/check',
      'color': const Color(0xFF6B7BFF),
    },
    {
      'icon': Icons.timer_rounded,
      'label': '番茄专注',
      'subtitle': '专心做一件事',
      'route': '/kid/tomato',
      'color': AppTokens.kidPink,
    },
    {
      'icon': Icons.card_giftcard_rounded,
      'label': '兑换奖励',
      'subtitle': '用星星换小礼物',
      'route': '/kid/reward',
      'color': AppTokens.kidBlue,
    },
    {
      'icon': Icons.handshake_rounded,
      'label': '亲子承诺',
      'subtitle': '和爸爸妈妈的约定',
      'route': '/kid/promise',
      'color': const Color(0xFF3FCE8E),
    },
  ];
}
