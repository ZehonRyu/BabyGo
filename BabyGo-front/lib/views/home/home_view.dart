import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/services/goal_service.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/theme/app_route_observer.dart';
import 'package:babygo_front/utils/safe.dart';

/// 「我」的主页：三块，从上到下都是自己的事。
///
/// 专注看板说清今天坐住了多久，今日待做是今天真要动手的那几件，目标是我为什么做。
/// 四个常用入口收成一行小图标——它们是工具，不该和「今天做什么」抢位置。
class HomeView extends StatefulWidget {
  const HomeView({super.key});

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> with RouteAware {
  final ApiService _api = Get.find();
  final GoalService _goalApi = Get.find();
  Map<String, dynamic> _focus = {};
  /// 今天要做完的（/goal/today，只放我自己的）
  List<Map<String, dynamic>> _today = const [];
  /// 我定过的目标全貌（/goal/list）
  List<Map<String, dynamic>> _goals = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute) appRouteObserver.subscribe(this, route);
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    super.dispose();
  }

  /// 从专注页 / 打卡页 / 气泡回来，数字得是新的。
  @override
  void didPopNext() => _load();

  Future<void> _load() async {
    // 三块数据各走各的：一块挂了不该把另外两块也拖成空白
    Map<String, dynamic> focus = {};
    try {
      focus = await _api.getTomatoSummary(days: 7);
    } catch (_) {}

    List<Map<String, dynamic>> today = const [];
    try {
      final data = await _goalApi.today();
      final items = data['items'];
      if (items is List) {
        today = items
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}

    List<Map<String, dynamic>> goals = const [];
    try {
      final data = await _goalApi.list();
      final items = data['items'];
      if (items is List) {
        goals = items
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where((g) => g['status'] == 'active' || g['status'] == 'pending')
            .toList();
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _focus = focus;
      _today = today;
      _goals = goals;
      _loading = false;
    });
  }

  String get _todayKey {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  /// 目标不能一键打勾。能靠时间证明的去番茄钟，证明不了的走拍照证据。
  Future<void> _openGoal(Map<String, dynamic> goal) async {
    final kind = Safe.str(goal['kind']);
    final unit = Safe.str(goal['unit']);
    final route = (kind == 'focus' || unit == '分钟') ? '/tomato' : '/check';
    await Get.toNamed(route, arguments: {
      if (route == '/check') 'goal_id': goal['id'],
      'subject_type': Safe.str(goal['subject_type'], 'user'),
      if (goal['subject_id'] != null) 'subject_id': goal['subject_id'],
    });
  }

  @override
  Widget build(BuildContext context) {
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
      body: LayoutBuilder(
        builder: (context, constraints) {
          // 一屏放完，不滚动。AI 是底栏中间那颗，不占布局高度。
          final usable = constraints.maxHeight - 26;
          final todoRoom = _todoRoom();
          const quick = 62.0;
          // 目标区吃掉剩下的高度，但至少要留 120：一张卡加两行
          final boardHeight =
              (usable - todoRoom - quick - 14 * 3 - 120).clamp(120.0, 240.0);
          // 高度实在不够（横屏、分屏、超大字体）就退回可滚动，
          // 宁可滑一下，也不能把卡片压成一条缝。
          if (usable < 470) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
              children: [
                SizedBox(height: 158, child: _focusBoard()),
                const SizedBox(height: 14),
                _quickRow(compact: true),
                const SizedBox(height: 14),
                _todoCard(compact: true),
                const SizedBox(height: 14),
                _goalCard(compact: true),
              ],
            );
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: boardHeight, child: _focusBoard()),
                const SizedBox(height: 14),
                _quickRow(),
                const SizedBox(height: 14),
                _todoCard(),
                const SizedBox(height: 14),
                // 目标吃掉剩下的高度：内容是有限的，卡片撑满一屏才不像没做完
                Expanded(child: _goalCard()),
              ],
            ),
          );
        },
      ),
    );
  }

  /// 待做最多三行，一行 46；一条都没有也给个能点的空态，不留一条缝。
  double _todoRoom() {
    final rows = _today.length.clamp(0, 3);
    return (54 + rows * 46).toDouble();
  }

  /// 专注看板：主页最该先看到的东西——今天到底坐住了多久。
  Widget _focusBoard() {
    final days = (_focus['days'] is List)
        ? (_focus['days'] as List).map((e) => Safe.mapOf(e)).toList()
        : <Map<String, dynamic>>[];
    final best = Safe.asInt(_focus['best_minutes']);

    return GestureDetector(
      onTap: () => Get.toNamed('/focus'),
      child: LayoutBuilder(
        builder: (context, box) {
          // 看板高度由外层分配，内部按剩余空间收缩，不写死像素。
          final compact = box.maxHeight < 172;
          return Container(
            padding: EdgeInsets.fromLTRB(
                18, compact ? 13 : 17, 18, compact ? 11 : 14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppTokens.primary, Color(0xFF7B6BFF)],
              ),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: AppTokens.primary.withOpacity(0.24),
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
                    const Text(
                      '专注看板',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white70,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '详情',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.white.withOpacity(0.8),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: Colors.white.withOpacity(0.8),
                    ),
                  ],
                ),
                SizedBox(height: compact ? 4 : 7),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _loading ? '–' : '${Safe.asInt(_focus['today_minutes'])}',
                      style: TextStyle(
                        fontSize: compact ? 34 : 44,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.5,
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(left: 6, bottom: compact ? 4 : 6),
                      child: const Text(
                        '分钟',
                        style: TextStyle(fontSize: 12.5, color: Colors.white70),
                      ),
                    ),
                    const Spacer(),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _boardChip('连续 ${Safe.asInt(_focus['streak'])} 天'),
                        const SizedBox(height: 5),
                        Text(
                          '今天 ${Safe.asInt(_focus['today_count'])} 个番茄',
                          style: const TextStyle(
                              fontSize: 10.5, color: Colors.white70),
                        ),
                      ],
                    ),
                  ],
                ),
                SizedBox(height: compact ? 6 : 10),
                Expanded(child: _weekBars(days, best)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _boardChip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.18),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 10.5, color: Colors.white),
      ),
    );
  }

  Widget _weekBars(List<Map<String, dynamic>> days, int best) {
    if (days.isEmpty) {
      return Center(
        child: Text(
          _loading ? '正在读取你的专注记录…' : '还没有记录，今天开始第一轮',
          style: const TextStyle(fontSize: 11.5, color: Colors.white70),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        // 柱子的高度只跟可用高度有关，屏幕矮就整体压矮。
        final maxBar = (box.maxHeight - 16).clamp(10.0, 140.0);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: days.map((day) {
            final minutes = Safe.asInt(day['minutes']);
            final isToday = Safe.str(day['date']) == _todayKey;
            final ratio = best <= 0 ? 0.0 : minutes / best;
            final height = minutes <= 0 ? 3.0 : 5 + ratio * (maxBar - 5);
            return Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    width: 15,
                    height: height,
                    decoration: BoxDecoration(
                      color: isToday
                          ? Colors.white
                          : Colors.white
                              .withOpacity(minutes <= 0 ? 0.18 : 0.42),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    Safe.str(day['label']).replaceFirst('周', ''),
                    style: TextStyle(
                      fontSize: 10,
                      color: isToday ? Colors.white : Colors.white60,
                      fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  /// 四个工具入口：一行小方块，不占「今天做什么」的位置。
  Widget _quickRow({bool compact = false}) {
    const items = [
      {'icon': Icons.check_circle_outline_rounded, 'label': '打卡', 'route': '/check', 'color': AppTokens.primary},
      {'icon': Icons.timer_outlined, 'label': '番茄', 'route': '/tomato', 'color': Color(0xFFEF5B6E)},
      {'icon': Icons.bar_chart_rounded, 'label': '统计', 'route': '/stats', 'color': Color(0xFF7B6BFF)},
      {'icon': Icons.card_giftcard_rounded, 'label': '兑换', 'route': '/reward', 'color': Color(0xFF00A3A3)},
    ];
    return SizedBox(
      height: compact ? 58 : 62,
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Get.toNamed(items[i]['route'] as String),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(
                          color: Color(0x0F1B2559),
                          blurRadius: 12,
                          offset: Offset(0, 3)),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(items[i]['icon'] as IconData,
                          size: 20, color: items[i]['color'] as Color),
                      const SizedBox(height: 4),
                      Text(
                        items[i]['label'] as String,
                        style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppTokens.textPrimary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 今日待做：今天真要动手的几件，做完就打勾，不做的就不列。
  Widget _todoCard({bool compact = false}) {
    final todo = _today.where((g) => g['done_today'] != true).toList();
    final done = _today.where((g) => g['done_today'] == true).toList();
    final allDone = todo.isEmpty && done.isNotEmpty;
    return _card(
      title: '今日待做',
      trailingText: allDone ? '都做完了' : '${done.length}/${_today.length}',
      trailingRoute: '/coach/diy',
      trailingLabel: '定目标',
      child: _today.isEmpty
          ? _emptyLine(_loading ? '正在读取今天的事…' : '今天还没有要做的，想加一件就点右边')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (allDone)
                  _emptyLine('今天的都做完了，剩下的就是别再加码。')
                else
                  ...todo.take(3).map(_todoRow),
                if (done.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 10,
                      children: done.take(3).map((g) {
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.check_circle_rounded,
                                size: 13, color: AppTokens.success),
                            const SizedBox(width: 3),
                            Text(Safe.str(g['title']),
                                style: const TextStyle(
                                    fontSize: 11, color: AppTokens.success)),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _todoRow(Map<String, dynamic> g) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  Safe.str(g['title'], '目标'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  [
                    Safe.str(g['standard']),
                    if (g['days_left'] != null)
                      '还剩 ${Safe.asInt(g['days_left'])} 天',
                  ].where((s) => s.isNotEmpty).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 11, color: AppTokens.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 32,
            child: FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => _openGoal(g),
              child: const Text('去完成',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }

  /// 目标：我为什么做、做到什么程度，一眼看全。
  Widget _goalCard({bool compact = false}) {
    return _card(
      title: '目标',
      trailingText: '${_goals.length}',
      trailingRoute: '/coach/diy',
      trailingLabel: '全部',
      child: _goals.isEmpty
          ? _emptyLine(_loading ? '正在读取…' : '还没有目标。和 AI 说一句，它帮你定第一个。')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ..._goals.take(3).map((g) {
                  final pending = Safe.str(g['status']) == 'pending';
                  return InkWell(
                    onTap: () => Get.toNamed('/coach/diy'),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: pending
                                  ? Colors.orange
                                  : (g['done_today'] == true
                                      ? AppTokens.success
                                      : AppTokens.primary.withOpacity(0.35)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(Safe.str(g['title'], '目标'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppTokens.textPrimary)),
                                const SizedBox(height: 1),
                                Text(
                                  [
                                    Safe.str(g['standard']),
                                    pending
                                        ? '等确认'
                                        : (g['done_today'] == true
                                            ? '今天做到了'
                                            : '今天还没'),
                                  ].where((s) => s.isNotEmpty).join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 11,
                                      color: AppTokens.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded,
                              size: 18, color: AppTokens.textSecondary),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 10),
                // 卡片撑满一屏，底下这段是留白里唯一该有的东西：再加一个目标的口
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Get.toNamed('/coach/diy'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTokens.primary.withOpacity(0.18)),
                      color: AppTokens.primary.withOpacity(0.04),
                    ),
                    child: const Text('+ 和 AI 说一句，再加一件',
                        style: TextStyle(
                            fontSize: 12, color: AppTokens.primary)),
                  ),
                ),
              ],
            ),
    );
  }

  /// 白卡外壳：标题 + 右上一个小入口 + 内容。
  Widget _card({
    required String title,
    required String trailingText,
    required String trailingRoute,
    required String trailingLabel,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0F1B2559),
              blurRadius: 14,
              offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppTokens.textPrimary)),
              const SizedBox(width: 6),
              Text(trailingText,
                  style: const TextStyle(
                      fontSize: 11.5, color: AppTokens.textSecondary)),
              const Spacer(),
              InkWell(
                onTap: () => Get.toNamed(trailingRoute),
                borderRadius: BorderRadius.circular(99),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(trailingLabel,
                          style: const TextStyle(
                              fontSize: 11.5, color: AppTokens.primary)),
                      const Icon(Icons.chevron_right_rounded,
                          size: 15, color: AppTokens.primary),
                    ],
                  ),
                ),
              ),
            ],
          ),
          child,
        ],
      ),
    );
  }

  Widget _emptyLine(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        text,
        style: TextStyle(
            fontSize: 11.5,
            height: 1.4,
            color: AppTokens.textSecondary.withOpacity(0.9)),
      ),
    );
  }
}
