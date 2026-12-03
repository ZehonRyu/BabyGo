import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/controllers/tomato_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/utils/date_util.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/theme/app_route_observer.dart';
import 'package:babygo_front/widgets/voice_assistant.dart';

/// 家长端首页：干净的数据看板，重点突出「待办」和「孩子状态」。
class HomeView extends StatefulWidget {
  @override
  _HomeViewState createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> with RouteAware, WidgetsBindingObserver {
  final UserController _userController = Get.find();
  final ChildController _childController = Get.find();
  final TomatoController _tomatoController = Get.find();
  final ApiService _api = Get.find();
  Map<String, dynamic> _summary = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute) {
      appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 从奖励页 / 督导页审批完返回：角标数字必须重新问一次后端，
  /// 否则「2」会一直挂着，看起来像没消掉。
  @override
  void didPopNext() {
    _loadData();
    _childController.fetchChildren();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadData();
  }

  Future<void> _loadData() async {
    if (_childController.children.isEmpty) {
      await _childController.fetchChildren();
    }
    try {
      final s = await _api.getHomeSummary();
      if (mounted) setState(() => _summary = s);
    } catch (_) {}
  }

  String _genderLabel(dynamic g) {
    if (g == 'male') return '男孩';
    if (g == 'female') return '女孩';
    if (g == 'other') return '宝贝';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final announcement = Safe.str(_summary['announcement']);
    final pendingReviews = Safe.asInt(_summary['pending_reviews']);
    final pendingExchanges = Safe.asInt(_summary['pending_exchanges']);
    final unaccepted = Safe.asInt(_summary['unaccepted_promises']);
    final todayChecks = Safe.asInt(_summary['today_checks']);
    final todoCount = pendingReviews + pendingExchanges + unaccepted;

    return Scaffold(
      backgroundColor: AppTokens.softBg,
      appBar: AppBar(
        title: const Text(
          '小成长星',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        backgroundColor: AppTokens.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        actions: [
          IconButton(
            tooltip: '个人中心',
            icon: const Icon(Icons.person_outline_rounded),
            onPressed: () => Get.toNamed('/profile'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        color: AppTokens.primary,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            if (announcement.isNotEmpty) ...[
              _announcement(announcement),
              const SizedBox(height: 14),
            ],
            _heroCard(todayChecks),
            const SizedBox(height: 12),
            _voiceEntry(),
            const SizedBox(height: 14),
            if (todoCount > 0) ...[
              _todoCard(pendingReviews, pendingExchanges, unaccepted),
              const SizedBox(height: 14),
            ],
            _sectionHeader('我的宝贝', actionText: '管理', onAction: () => Get.toNamed('/child/list')),
            const SizedBox(height: 10),
            Obx(() => _childrenArea()),
            const SizedBox(height: 22),
            _sectionHeader('快捷入口'),
            const SizedBox(height: 10),
            _quickGrid(),
          ],
        ),
      ),
    );
  }

  /// 语音助手执行成功后：星星余额在孩子列表里，必须重新拉一次才会变。
  void _refreshAfterAssistant() {
    _childController.fetchChildren();
    _loadData();
  }

  /// 语音助手入口：一句话记录，不做多轮对话。
  Widget _voiceEntry() {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () async {
        final applied = await openVoiceAssistant(kidMode: false);
        if (applied == true) _refreshAfterAssistant();
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0F1B2559),
              blurRadius: 14,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppTokens.primary, Color(0xFF8B7BFF)],
                ),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(Icons.mic_rounded,
                  color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '说一句，我帮你记',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppTokens.textPrimary,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    '比如「给宝宝加 5 颗星」或「今天表现怎么样」',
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

  Widget _announcement(String text) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFE7B0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.campaign_rounded, color: Color(0xFFE08A00), size: 20),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: Color(0xFF7A5200),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroCard(int todayChecks) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTokens.primary, Color(0xFF7B6BFF)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTokens.primary.withOpacity(0.26),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.timer_outlined, size: 17, color: Colors.white70),
              const SizedBox(width: 6),
              const Text(
                '专注计时器',
                style: TextStyle(fontSize: 13.5, color: Colors.white70),
              ),
              const Spacer(),
              Obx(() => Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      _tomatoController.statusText.value,
                      style: const TextStyle(fontSize: 11.5, color: Colors.white),
                    ),
                  )),
            ],
          ),
          const SizedBox(height: 12),
          Obx(() => Text(
                DateUtil.formatTime(_tomatoController.remainingSeconds.value),
                style: const TextStyle(
                  fontSize: 46,
                  height: 1.05,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: 1,
                ),
              )),
          const SizedBox(height: 14),
          Container(height: 1, color: Colors.white.withOpacity(0.16)),
          const SizedBox(height: 12),
          Row(
            children: [
              _heroStat('今日打卡', '$todayChecks 次'),
              Container(
                width: 1,
                height: 26,
                color: Colors.white.withOpacity(0.18),
                margin: const EdgeInsets.symmetric(horizontal: 18),
              ),
              _heroStat('家庭成员', '${_childController.children.length} 位'),
              const Spacer(),
              GestureDetector(
                onTap: () => Get.toNamed('/tomato'),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.play_arrow_rounded,
                          size: 17, color: AppTokens.primary),
                      SizedBox(width: 3),
                      Text(
                        '去专注',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTokens.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            )),
        const SizedBox(height: 2),
        Text(label,
            style: const TextStyle(fontSize: 11.5, color: Colors.white60)),
      ],
    );
  }

  Widget _todoCard(int reviews, int exchanges, int promises) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F1B2559),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          if (reviews > 0)
            _todoItem(Icons.fact_check_outlined, '待审核', reviews,
                const Color(0xFFF08A24), '/family/supervise'),
          if (exchanges > 0)
            _todoItem(Icons.redeem_rounded, '待兑换', exchanges,
                const Color(0xFF3B82F6), '/reward'),
          if (promises > 0)
            _todoItem(Icons.handshake_outlined, '待确认', promises,
                const Color(0xFF10B981), '/promise'),
        ],
      ),
    );
  }

  Widget _todoItem(IconData icon, String label, int count, Color color, String route) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Get.toNamed(route),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            children: [
              Badge(
                label: Text('$count'),
                backgroundColor: color,
                child: Icon(icon, size: 24, color: color),
              ),
              const SizedBox(height: 7),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppTokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionHeader(String title, {String? actionText, VoidCallback? onAction}) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppTokens.textPrimary,
            ),
          ),
          const Spacer(),
          if (actionText != null)
            GestureDetector(
              onTap: onAction,
              child: Row(
                children: [
                  Text(
                    actionText,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppTokens.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded,
                      size: 18, color: AppTokens.primary),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _childrenArea() {
    if (_childController.isLoading.value) {
      return const SizedBox(
        height: 120,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_childController.children.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 28),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            const Icon(Icons.child_care_rounded,
                size: 40, color: Color(0xFFCBD2E0)),
            const SizedBox(height: 10),
            const Text('还没有添加儿童',
                style: TextStyle(color: AppTokens.textSecondary)),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Get.toNamed('/child/list'),
              child: const Text('添加儿童'),
            ),
          ],
        ),
      );
    }
    return Column(
      children: _childController.children.map((raw) {
        final child = Safe.mapOf(raw);
        final gender = _genderLabel(child['gender']);
        final ageText = Safe.ageLabel(child['age']);
        final score = Safe.asDouble(child['available_score']);
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0F1B2559),
                blurRadius: 14,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: Color(0xFFEEF1FF),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    Safe.initial(child),
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: AppTokens.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      Safe.name(child),
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: AppTokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      gender.isEmpty ? ageText : '$ageText · $gender',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7E2),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.star_rounded,
                        size: 16, color: AppTokens.star),
                    const SizedBox(width: 4),
                    Text(
                      score.toStringAsFixed(0),
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFB87700),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _quickGrid() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F1B2559),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(8),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4,
          childAspectRatio: 0.86,
          crossAxisSpacing: 4,
          mainAxisSpacing: 8,
        ),
        itemCount: _menuItems.length,
        itemBuilder: (context, index) {
          final item = _menuItems[index];
          final badge = item['badgeKey'] != null
              ? Safe.asInt(_summary[item['badgeKey']])
              : 0;
          return InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => Get.toNamed(item['route']),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Badge(
                  isLabelVisible: badge > 0,
                  label: Text('$badge'),
                  backgroundColor: AppTokens.danger,
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: (item['color'] as Color).withOpacity(0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(item['icon'] as IconData,
                        size: 22, color: item['color'] as Color),
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  item['label'] as String,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: AppTokens.textSecondary,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

final List<Map<String, dynamic>> _menuItems = [
  {
    'icon': Icons.visibility_outlined,
    'label': '督导',
    'route': '/family/supervise',
    'color': Color(0xFFF08A24),
    'badgeKey': 'pending_reviews',
  },
  {
    'icon': Icons.check_circle_outline,
    'label': '打卡',
    'route': '/check',
    'color': Color(0xFF5B6CFF),
  },
  {
    'icon': Icons.timer_outlined,
    'label': '番茄专注',
    'route': '/tomato',
    'color': Color(0xFFEF5B6E),
  },
  {
    'icon': Icons.card_giftcard_rounded,
    'label': '奖励',
    'route': '/reward',
    'color': Color(0xFF3B9EFF),
    'badgeKey': 'pending_exchanges',
  },
  {
    'icon': Icons.description_outlined,
    'label': '承诺书',
    'route': '/promise',
    'color': Color(0xFF10B981),
    'badgeKey': 'unaccepted_promises',
  },
  {
    'icon': Icons.tune_rounded,
    'label': '奖励配置',
    'route': '/check/reward-config',
    'color': Color(0xFFE0A100),
  },
  {
    'icon': Icons.bar_chart_rounded,
    'label': '统计',
    'route': '/stats',
    'color': Color(0xFF7B6BFF),
  },
  {
    'icon': Icons.face_retouching_natural_rounded,
    'label': '儿童档案',
    'route': '/child/list',
    'color': Color(0xFFB267E0),
  },
];
