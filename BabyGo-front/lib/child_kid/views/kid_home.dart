import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/controllers/bond_controller.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/controllers/tomato_controller.dart';
import 'package:babygo_front/controllers/task_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/services/bond_service.dart';
import 'package:babygo_front/services/goal_service.dart';
import 'package:babygo_front/utils/date_util.dart';
import 'package:babygo_front/utils/storage_util.dart';
import 'package:babygo_front/widgets/parent_gate.dart';
import 'package:babygo_front/widgets/game_widgets.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/kid_decor.dart';
import 'package:babygo_front/widgets/star_bubble.dart';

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
  final GoalService _goalService = Get.find();
  late Worker _checkRecordsWorker;

  /// 家长/教练发过来的目标：点头才生效，所以得放在孩子看得到的地方。
  List<Map<String, dynamic>> _invites = const [];

  /// 家长定的「自律约定」：同样要孩子自己点头。
  /// 这块以前只有家长那侧有页面，孩子什么也看不到，
  /// 于是卡片永远停在「待确认」——两边都点不了，就是这个原因。
  List<Map<String, dynamic>> _commitments = const [];

  int todayCheckCount = 0;
  int consecutiveDays = 0;
  Map<String, dynamic>? _todayPlan;
  final GlobalKey _headerKey = GlobalKey();
  double _headerHeight = 200;

  @override
  void initState() {
    super.initState();
    _loadTodayStats();
    _loadInvites();
    // 从打卡页返回后同步刷新今日统计，避免首页数字停留在旧值。
    _checkRecordsWorker = ever(_taskController.checkRecords, (_) {
      _loadTodayStats();
    });
    _reportPresence();
  }

  /// 给家长那边报个到：只是「这台设备还连着」，不是位置、也不是使用明细。
  /// 家长侧据此判断「几天没连上」，分不出卸载、关机、没网、丢手机，所以只陈述事实。
  Future<void> _reportPresence() async {
    try {
      final bonds = await Get.find<BondService>().myBonds();
      if (bonds.isEmpty) return;
      final first = Map<String, dynamic>.from(bonds.first as Map);
      final id = first['bond']?['id'];
      final bondId = id is int ? id : int.tryParse('$id');
      if (bondId == null) return;
      await Get.find<BondService>().deviceHeartbeat(bondId);
    } catch (_) {}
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

  void _measureHeader() {
    final ctx = _headerKey.currentContext;
    if (ctx == null) return;
    final h = ctx.size?.height;
    if (h == null) return;
    if ((h - _headerHeight).abs() > 0.5) {
      setState(() => _headerHeight = h);
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureHeader());
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _showExitDialog(context);
      },
      child: Scaffold(
        // 透明：圆角镂空看到下方滚动内容/背景，而不是米色楔形。
        backgroundColor: Colors.transparent,
        body: Stack(
          fit: StackFit.expand,
          children: [
            KidBackdrop(
              colors: const [Color(0xFFFFF0D6), AppTokens.kidBg],
              kidMode: true,
              child: SingleChildScrollView(
                // 头部是圆角卡片，贴着它的第一块内容要再让出一点，
                // 否则上沿会被那 32 的圆角咬掉一截（实测「有件事…」标题会消失）。
                padding: EdgeInsets.only(top: _headerHeight + 10),
                child: Column(
                  children: [
                    _buildScoreBoard(),
                    _buildGoalInvite(),
                    _buildCommitmentInvite(),
                    _buildTodayGoal(),
                    _buildTomatoStatus(),
                    _buildMenu(),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: KeyedSubtree(
                key: _headerKey,
                child: _buildHeader(),
              ),
            ),
            Positioned(
              right: 16,
              bottom: 20,
              child: _buildStarOrb(),
            ),
          ],
        ),
      ),
    );
  }


  Future<void> _loadInvites() async {
    final child = _childController.selectedChild.value;
    final childId = (child['id'] as num?)?.toInt();
    if (childId == null) return;
    try {
      final data = await _goalService.list(subjectType: 'child', subjectId: childId);
      final items = data['items'];
      if (!mounted) return;
      setState(() {
        _invites = (items is List)
            ? items
                .map((e) => Map<String, dynamic>.from(e as Map))
                .where((g) => g['status'] == 'pending')
                .toList()
            : const [];
      });
    } catch (_) {}
    _loadCommitments();
  }

  /// 拉一次「我这段家庭关系」+「里面还没确认的约定」。
  Future<void> _loadCommitments() async {
    try {
      final bonds = await Get.find<BondService>().myBonds();
      if (bonds.isEmpty) return;
      final bond = Map<String, dynamic>.from(bonds.first as Map);
      final id = (bond['bond']?['id'] as num?)?.toInt() ?? 0;
      if (id == 0) return;
      final list = await Get.find<BondService>().commitments(id);
      if (!mounted) return;
      setState(() {
        _commitments = list
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where((c) => c['status'] == 'pending' && c['accepted'] != true)
            .toList();
      });
    } catch (_) {}
  }

  /// 答应一条约定。
  ///
  /// 确认只在服务端落库，本机的应用限制是另一件事——
  /// 所以这里先确认，再由执行器决定能不能真拦住；拦不住就直说，别哄孩子。
  Future<void> _answerCommitment(Map<String, dynamic> item, bool accept) async {
    final id = (item['id'] as num?)?.toInt();
    if (id == null) return;
    if (!accept) {
      Get.snackbar('好，先不答应', '这条还留着，你想好了随时可以答应',
          snackPosition: SnackPosition.BOTTOM);
      return;
    }
    try {
      Map<String, dynamic> rules = {};
      try {
        final raw = item['rules_json']?.toString() ?? '{}';
        rules = Map<String, dynamic>.from(
            (const JsonDecoder()).convert(raw) as Map);
      } catch (_) {}
      await Get.find<BondService>().acceptCommitment(id);
      final applied = await Get.find<BondController>()
          .applyLocally(id, rules)
          .catchError((_) => false);
      await _loadCommitments();
      if (!mounted) return;
      Get.snackbar(
        applied ? '好，就这么说定了' : '答应了，但这台手机拦不住 App',
        applied ? '这一期从今天开始算' : '规则记下了，换个手机才管得住',
        snackPosition: SnackPosition.BOTTOM,
      );
    } catch (_) {
      if (!mounted) return;
      Get.snackbar('没连上', '等下再试一次', snackPosition: SnackPosition.BOTTOM);
    }
  }

  Future<void> _answerInvite(Map<String, dynamic> goal, bool accept) async {
    final id = (goal['id'] as num?)?.toInt();
    if (id == null) return;
    try {
      if (accept) {
        await _goalService.confirm(id);
      } else {
        await _goalService.reject(id);
      }
      await _loadInvites();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(accept ? '好，今天就开始' : '已告诉他，换个说法再来'),
        behavior: SnackBarBehavior.floating,
      ));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('没连上，等下再试'),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  /// 孩子端的「约定」，不是「任务」：可以说不。
  /// 家长定的「自律约定」：孩子自己点头才生效。
  ///
  /// 和孩子端的目标邀请分开写，是因为这是两回事：
  /// 目标是「一起做点什么」，约定是「我这台手机会不会替我拦着点」。
  /// 后者必须本人授权，所以按钮文案也要说清楚这一点。
  Widget _buildCommitmentInvite() {
    if (_commitments.isEmpty) return const SizedBox.shrink();
    final item = _commitments.first;
    Map<String, dynamic> rules = {};
    try {
      rules = Map<String, dynamic>.from(
          (const JsonDecoder()).convert(item['rules_json']?.toString() ?? '{}') as Map);
    } catch (_) {}
    final minutes = rules['daily_minutes'];
    final more = _commitments.length - 1;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTokens.kidPrimary.withOpacity(0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.handshake_rounded,
                    size: 15, color: AppTokens.kidPrimary),
                const SizedBox(width: 6),
                Text(
                  more > 0
                      ? '有件事想和你约好（还有 $more 件）'
                      : '有件事想和你约好',
                  style: const TextStyle(
                      fontSize: 11.5, color: AppTokens.kidPrimaryDark),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('${item['title'] ?? '约定'}',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              minutes != null
                  ? '每天专注 $minutes 分钟${_commitmentBlockText(rules)}'
                  : '会替你挡掉一些 App${_commitmentBlockText(rules)}',
              style: const TextStyle(fontSize: 12, color: AppTokens.textSecondary),
            ),
            const SizedBox(height: 6),
            const Text('你答应了，这台手机才会照做。不答应也没关系。',
                style: TextStyle(
                    fontSize: 11.5,
                    height: 1.45,
                    color: AppTokens.textSecondary)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTokens.kidPrimary,
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: () => _answerCommitment(item, true),
                    child: const Text('好，我答应'),
                  ),
                ),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: () => _answerCommitment(item, false),
                  child: const Text('先不要'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _commitmentBlockText(Map<String, dynamic> rules) {
    final cats = rules['blocked_categories'];
    if (cats is List && cats.isNotEmpty) {
      const names = {
        'social': '社交',
        'game': '游戏',
        'video': '视频',
        'shopping': '购物',
      };
      final label = cats
          .map((e) => names['$e'] ?? '$e')
          .where((e) => e.isNotEmpty)
          .join('、');
      if (label.isNotEmpty) return '，挡掉$label';
    }
    final pkgs = rules['blocked_packages'];
    if (pkgs is List && pkgs.isNotEmpty) return '，挡掉 ${pkgs.length} 个 App';
    return '';
  }

  Widget _buildGoalInvite() {
    if (_invites.isEmpty) return const SizedBox.shrink();
    final g = _invites.first;
    final standard = '${g['standard'] ?? ''}';
    final why = '${g['why'] ?? ''}';
    final more = _invites.length - 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTokens.kidPrimary.withOpacity(0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.favorite_rounded, size: 15, color: AppTokens.kidPink),
                const SizedBox(width: 6),
                Text(
                  more > 0 ? '有件事想和你一起做（还有 $more 件）' : '有件事想和你一起做',
                  style: const TextStyle(fontSize: 11.5, color: AppTokens.kidPrimaryDark),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('${g['title'] ?? ''}',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            if (standard.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(standard,
                  style: const TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
            ],
            if (why.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('「$why」',
                  style: const TextStyle(fontSize: 11.5, height: 1.45, color: AppTokens.textSecondary)),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTokens.kidPrimary,
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: () => _answerInvite(g, true),
                    child: const Text('好呀，试试'),
                  ),
                ),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: () => _answerInvite(g, false),
                  child: const Text('还不想'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 右下角的星：点开就聊，聊完盖住当前页，关掉原样回来。
  Widget _buildStarOrb() {
    final child = _childController.selectedChild.value;
    final childId = child.isNotEmpty ? (child['id'] as num?)?.toInt() : null;
    return GestureDetector(
      onTap: () async {
        final applied = await openStarBubble(
          kidMode: true,
          childId: childId,
          childName: child.isNotEmpty ? '${child['name']}' : null,
        );
        if (applied == true) _refreshAfterVoice();
      },
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFC46B), AppTokens.kidPink],
          ),
          boxShadow: [
            BoxShadow(
              color: AppTokens.kidPink.withOpacity(0.34),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: const Icon(Icons.auto_awesome_rounded,
            color: Colors.white, size: 27),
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
    final topPadding = MediaQuery.paddingOf(context).top;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFB74D), Color(0xFFFF8A65)],
          ),
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
        ),
        child: Stack(
          children: [
            Positioned(
              left: -14,
              top: 52,
              child: Icon(Icons.cloud_rounded,
                  size: 72, color: Colors.white.withOpacity(0.22)),
            ),
            Positioned(
              right: 54,
              top: topPadding + 8,
              child: Icon(Icons.cloud_rounded,
                  size: 34, color: Colors.white.withOpacity(0.28)),
            ),
            Positioned(
              left: 70,
              top: topPadding + 28,
              child: Icon(Icons.auto_awesome_rounded,
                  size: 16, color: Colors.white.withOpacity(0.5)),
            ),
            Positioned(
              right: -10,
              bottom: 4,
              child: Icon(Icons.cloud_rounded,
                  size: 56, color: Colors.white.withOpacity(0.18)),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(height: topPadding),
                SizedBox(
                  height: kToolbarHeight,
                  child: NavigationToolbar(
                    middle: const Text(
                      '小成长星',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 20,
                        letterSpacing: 2,
                        color: Colors.white,
                      ),
                    ),
                    trailing: IconButton(
                      tooltip: '家长解锁退出',
                      icon: const Icon(Icons.lock_outline, color: Colors.white),
                      onPressed: () => _showExitDialog(context),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 26),
                  child: Obx(() {
                    final child =
                        _childController.selectedChild.value.isNotEmpty
                            ? _childController.selectedChild.value
                            : (_childController.children.isNotEmpty
                                ? _childController.children[0]
                                : {'name': '宝贝'});
                    final tipRaw =
                        _todayPlan?['habit']?['encouragement']?.toString();
                    final tip = (tipRaw != null &&
                            tipRaw.isNotEmpty &&
                            !_looksBroken(tipRaw))
                        ? tipRaw
                        : '今天也要加油哦！';
                    final score =
                        ((child['available_score'] ?? 0) as num).toInt();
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
                          padding:
                              const EdgeInsets.only(left: 8, top: 6, right: 2),
                          child: LevelBadge(score: score),
                        ),
                      ],
                    );
                  }),
                ),
              ],
            ),
          ],
        ),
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

  /// 小孩视图里不提供「退出登录」「结束关系」。
  ///
  /// 唯一留着的出口是「家长解锁」——它要家长密码，孩子打不开；
  /// 家长把自己手机交给孩子用时，靠它切回自己的空间。
  /// 提供「点这里就能自由」的按钮既拦不住孩子，又给了错误暗示，所以不做。
  /// 退出小孩模式。
  ///
  /// 为什么默认一定要密码：小孩会话是服务端换出来的一张新令牌，本地没有任何东西
  /// 能还原家长身份，所以「不给密码就退出」做不到「回到家长空间」——只能做到登出。
  /// 于是这个开关的含义就是：开着 = 要密码才能走（换回家长令牌），
  /// 关着 = 不拦，但会退出登录、回到登录页，孩子依然到不了家长空间。
  Future<void> _showExitDialog(BuildContext context) async {
    final locked = StorageUtil().getKidExitLockEnabled();
    if (!locked) {
      final ok = await Get.dialog<bool>(
            AlertDialog(
              title: const Text('退出小孩模式'),
              content: const Text('退出后要重新登录才能进来。确定退出吗？'),
              actions: [
                TextButton(
                  onPressed: () => Get.back(result: false),
                  child: const Text('再待会儿'),
                ),
                FilledButton(
                  onPressed: () => Get.back(result: true),
                  child: const Text('退出'),
                ),
              ],
            ),
          ) ??
          false;
      if (!ok) return;
      _userController.logout();
      Get.offAllNamed('/login');
      return;
    }

    await ParentGate.challenge(
      title: '家长解锁',
      message: '输入家长密码，回到自己的空间',
      exchangeToParent: true,
    );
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
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppTokens.kidPink),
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
