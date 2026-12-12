import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/services/coach_service.dart';
import 'package:babygo_front/services/goal_service.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/widgets/star_bubble.dart';
import 'package:babygo_front/widgets/relation_ui.dart';

/// 教练页：目标在这里，教练也在这里。
///
/// 上面是已经生效的目标（我 / 孩子），中间是对话聊出来的草案，确认才落库。
/// 不再有「填一个标题就算目标」的表单——那种目标没人能判断做没做到。
class CoachDiyView extends StatefulWidget {
  const CoachDiyView({super.key});

  @override
  State<CoachDiyView> createState() => _CoachDiyViewState();
}

class _CoachDiyViewState extends State<CoachDiyView> {
  final CoachService _coach = Get.find();
  final GoalService _goalApi = Get.find();
  final ApiService _api = Get.find();

  List<dynamic> _personas = const [];
  Map<String, dynamic>? _active;
  bool _loading = true;

  /// 目标属于谁：自己，还是某个孩子。
  String _subjectType = 'user';
  int _subjectId = 0;
  String _subjectName = '我';
  List<Map<String, dynamic>> _children = const [];

  List<Map<String, dynamic>> _goals = const [];
  int _maxGoals = 3;
  Map<String, dynamic>? _draft;
  bool _committing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _coach.personas();
      if (!mounted) return;
      setState(() {
        _personas = list;
        _active = list.isNotEmpty ? Map<String, dynamic>.from(list.first as Map) : null;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
    await _loadChildren();
    await _loadGoals();
  }

  Future<void> _loadChildren() async {
    try {
      final list = await _api.getChildren();
      if (!mounted) return;
      setState(() {
        _children = (list is List)
            ? list.map((e) => Map<String, dynamic>.from(e as Map)).toList()
            : const [];
      });
    } catch (_) {}
  }

  Future<void> _loadGoals() async {
    try {
      final data = await _goalApi.list(
        subjectType: _subjectType,
        subjectId: _subjectType == 'user' ? null : _subjectId,
      );
      if (!mounted) return;
      setState(() {
        final items = data['items'];
        _goals = (items is List)
            ? items.map((e) => Map<String, dynamic>.from(e as Map)).toList()
            : const [];
        _maxGoals = Safe.asInt(data['max'], 3);
        _subjectName = Safe.str(
            data['subject_name'], _subjectType == 'user' ? '我' : _subjectName);
      });
    } catch (_) {}
  }

  void _pick(Map<String, dynamic> p) {
    setState(() {
      _active = p;
      _draft = null;
    });
  }

  Future<void> _chooseSubject(String type, int id, String name) async {
    if (_subjectType == type && (_subjectType == 'user' || _subjectId == id)) return;
    setState(() {
      _subjectType = type;
      _subjectId = id;
      _subjectName = name;
      _goals = const [];
      _draft = null;
    });
    await _loadGoals();
  }

  Future<void> _createPersona() async {
    final name = TextEditingController();
    String style = 'steady';
    final result = await Get.dialog<Map<String, dynamic>>(StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('新建一位教练'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: '名字', hintText: '比如：老陈'),
              maxLength: 20,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: _styles.entries
                  .map((e) => ChoiceChip(
                        label: Text(e.value),
                        selected: style == e.key,
                        showCheckmark: false,
                        onSelected: (_) => setDialogState(() => style = e.key),
                      ))
                  .toList(),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: const Text('取消')),
          TextButton(
              onPressed: () =>
                  Get.back(result: {'name': name.text.trim(), 'style': style}),
              child: const Text('创建')),
        ],
      ),
    ));
    if (result == null || (result['name'] as String).isEmpty) return;
    try {
      final p = await _coach.createPersona(result);
      await _load();
      _pick(Map<String, dynamic>.from(p as Map));
    } catch (e) {
      Get.snackbar('没建成', '$e', snackPosition: SnackPosition.BOTTOM);
    }
  }

  /// 草案不在这页聊出来：统一交给小星气泡，聊完把结果带回来。
  Future<void> _openBubble({
    String? preset,
    Map<String, dynamic>? current,
  }) async {
    final applied = await openStarBubble(
      kidMode: false,
      childId: _subjectType == 'child' ? _subjectId : null,
      childName: _subjectType == 'child' ? _subjectName : null,
      preset: preset,
      current: current,
    );
    if (applied == true) await _loadGoals();
  }

  /// 点了才算数：草案 → 目标 + 今天那件事。
  Future<void> _commitDraft() async {
    final draft = _draft;
    if (draft == null || _committing) return;
    setState(() => _committing = true);
    try {
      final goal = await _goalApi.commit({
        'title': draft['title'],
        'why': draft['why'],
        'kind': draft['kind'],
        'daily_target': draft['daily_target'],
        'unit': draft['unit'],
        'times_per_week': draft['times_per_week'],
        'period_days': draft['period_days'],
        'reward_score': draft['reward_score'],
        'first_step': draft['first_step'],
        'subject_type': draft['subject_type'],
        if (draft['subject_id'] != null) 'subject_id': draft['subject_id'],
        if (draft['persona_id'] != null) 'persona_id': draft['persona_id'],
      });
      if (!mounted) return;
      final pending = Safe.str(goal['status']) == 'pending';
      setState(() => _draft = null);
      await _loadGoals();
      Get.snackbar(
        pending ? '已发给她/他' : '开始了',
        pending
            ? '等$_subjectName 自己点同意，才真正生效'
            : '今天是第一天：${Safe.str(goal['first_step'])}',
        snackPosition: SnackPosition.BOTTOM,
      );
    } catch (e) {
      final msg = ApiService.serverMessage(e) ?? '没建成，稍后再试';
      Get.snackbar('没建成', msg, snackPosition: SnackPosition.BOTTOM);
    } finally {
      if (mounted) setState(() => _committing = false);
    }
  }

  /// 今天做到了。复用老的打卡接口，星星、统计都是同一条。
  Future<void> _checkToday(Map<String, dynamic> goal) async {
    final taskId = goal['task_id'];
    if (taskId == null) {
      Get.snackbar('这个目标没有执行项', '重新定一个吧', snackPosition: SnackPosition.BOTTOM);
      return;
    }
    try {
      await _api.createCheckRecord({
        'task_id': taskId,
        'check_type': 'homework',
        'content': '完成：${Safe.str(goal['first_step'])}',
        'subject_type': _subjectType,
        if (_subjectType != 'user') 'subject_id': _subjectId,
      });
      await _loadGoals();
      if (mounted) {
        Get.snackbar('记下了', '今天这一格亮了', snackPosition: SnackPosition.BOTTOM);
      }
    } catch (e) {
      final msg = ApiService.serverMessage(e) ?? '没记上，稍后再试';
      Get.snackbar('没记上', msg, snackPosition: SnackPosition.BOTTOM);
    }
  }

  Future<void> _showReview(Map<String, dynamic> goal) async {
    try {
      final data = await _goalApi.review(Safe.asInt(goal['id']));
      final done = Safe.asInt(data['week_done']);
      final target = Safe.asInt(data['week_target'], 7);
      final left = data['days_left'];
      await Get.dialog(AlertDialog(
        title: Text(Safe.str(goal['title'], '这个目标')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('这周 $done / $target 次',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(Safe.str(data['advice']),
                style: const TextStyle(fontSize: 12.5, color: AppTokens.textSecondary)),
            if (left != null) ...[
              const SizedBox(height: 6),
              Text('还剩 $left 天',
                  style: const TextStyle(fontSize: 11.5, color: AppTokens.textSecondary)),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: const Text('知道了')),
        ],
      ));
    } catch (_) {
      Get.snackbar('读不到进度', '稍后再试', snackPosition: SnackPosition.BOTTOM);
    }
  }

  Future<void> _endGoal(Map<String, dynamic> goal) async {
    final id = Safe.asInt(goal['id']);
    final pending = Safe.str(goal['status']) == 'pending';
    final ok = await Get.dialog<bool>(AlertDialog(
      title: Text(pending ? '撤回这个目标？' : '结束这个目标？'),
      content: Text(pending
          ? '$_subjectName 还没看到它，撤回就没了。'
          : '记录会留着，只是不再提醒。做到一半也不算失败。'),
      actions: [
        TextButton(onPressed: () => Get.back(result: false), child: const Text('再想想')),
        FilledButton(onPressed: () => Get.back(result: true), child: const Text('确定')),
      ],
    ));
    if (ok != true) return;
    try {
      if (pending) {
        await _goalApi.reject(id);
      } else {
        await _goalApi.end(id);
      }
      await _loadGoals();
    } catch (_) {
      Get.snackbar('没成功', '稍后再试', snackPosition: SnackPosition.BOTTOM);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTokens.softBg,
      appBar: const RelationAppBar(title: '教练'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                await _loadChildren();
                await _loadGoals();
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  if (_personas.isNotEmpty) ...[
                    _personaStrip(),
                    const SizedBox(height: 14),
                  ],
                  _subjectBar(),
                  const SizedBox(height: 12),
                  _goalSection(),
                  if (_draft != null) ...[
                    const SizedBox(height: 12),
                    _draftCard(),
                  ],
                  const SizedBox(height: 12),
                  _chatCard(),
                ],
              ),
            ),
    );
  }

  static const _styles = {
    'steady': '平稳',
    'strict': '严格',
    'gentle': '温和',
  };

  Widget _personaStrip() {
    return SizedBox(
      height: 88,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _personas.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          if (index == _personas.length) {
            return GestureDetector(
              onTap: _createPersona,
              child: Container(
                width: 88,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTokens.primary.withOpacity(0.4)),
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_rounded, color: AppTokens.primary, size: 24),
                    SizedBox(height: 6),
                    Text('新建教练',
                        style: TextStyle(fontSize: 11.5, color: AppTokens.primary)),
                  ],
                ),
              ),
            );
          }
          final p = Map<String, dynamic>.from(_personas[index] as Map);
          final selected = _active?['id'] == p['id'];
          return GestureDetector(
            onTap: () => _pick(p),
            child: Container(
              width: 88,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              decoration: BoxDecoration(
                color: selected ? AppTokens.primary : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: selected ? AppTokens.primary : Colors.grey.shade300),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.psychology_rounded,
                      color: selected ? Colors.white : AppTokens.primary, size: 22),
                  const SizedBox(height: 5),
                  Text(Safe.str(p['name'], '教练'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          color: selected ? Colors.white : AppTokens.textPrimary)),
                  const SizedBox(height: 2),
                  Text(_styles[Safe.str(p['style'])] ?? '平稳',
                      style: TextStyle(
                          fontSize: 10,
                          color: selected ? Colors.white70 : AppTokens.textSecondary)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// 谁的目标：自己，或者某个孩子。给孩子的目标要孩子点头才生效。
  Widget _subjectBar() {
    final chips = <Widget>[
      _subjectChip('我', _subjectType == 'user', () => _chooseSubject('user', 0, '我')),
      ..._children.map((c) => _subjectChip(
            Safe.str(c['name'], '孩子'),
            _subjectType == 'child' && _subjectId == Safe.asInt(c['id']),
            () => _chooseSubject(
                'child', Safe.asInt(c['id']), Safe.str(c['name'], '孩子')),
          )),
    ];
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) => Center(child: chips[i]),
      ),
    );
  }

  Widget _subjectChip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppTokens.primary : Colors.white,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
              color: selected ? AppTokens.primary : const Color(0xFFE3E6EF)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? Colors.white : AppTokens.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _goalSection() {
    final running = _goals
        .where((g) => ['active', 'pending'].contains(Safe.str(g['status'])))
        .length;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(color: Color(0x0F1B2559), blurRadius: 14, offset: Offset(0, 4)),
          ]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('$_subjectName的目标',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const Spacer(),
              Text('$running / $_maxGoals',
                  style: const TextStyle(fontSize: 11.5, color: AppTokens.textSecondary)),
            ],
          ),
          if (_goals.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text('还没有目标。在下面说一句你想改的事，它会帮你压缩成今天能做的一件。',
                  style: TextStyle(fontSize: 12.5, height: 1.5, color: AppTokens.textSecondary)),
            )
          else
            ..._goals.map(_goalTile),
        ],
      ),
    );
  }

  Widget _goalTile(Map<String, dynamic> g) {
    final status = Safe.str(g['status']);
    final pending = status == 'pending';
    final active = status == 'active';
    final doneToday = g['done_today'] == true;
    final left = g['days_left'];

    final (label, color) = switch (status) {
      'pending' => ('等确认', AppTokens.accent),
      'active' => ('进行中', AppTokens.primary),
      'done' => ('已结束', AppTokens.success),
      'rejected' => ('已撤回', AppTokens.textSecondary),
      _ => ('已暂停', AppTokens.textSecondary),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: AppTokens.softBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(Safe.str(g['title'], '目标'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(label, style: TextStyle(fontSize: 10.5, color: color)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              Safe.str(g['standard']),
              if (left != null && active) '还剩 $left 天',
            ].where((s) => s.isNotEmpty).join(' · '),
            style: const TextStyle(fontSize: 11.5, color: AppTokens.textSecondary),
          ),
          if (Safe.str(g['why']).isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(Safe.str(g['why']),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: AppTokens.textSecondary)),
          ],
          if (pending) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.lock_clock_rounded, size: 14, color: AppTokens.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('等$_subjectName 自己点同意才生效',
                      style: const TextStyle(fontSize: 11.5, color: AppTokens.accent)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              if (active)
                doneToday
                    ? Row(
                        children: [
                          const Icon(Icons.check_circle_rounded,
                              size: 16, color: AppTokens.success),
                          const SizedBox(width: 4),
                          const Text('今天已完成',
                              style: TextStyle(fontSize: 12, color: AppTokens.success)),
                        ],
                      )
                    : FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => _checkToday(g),
                        child: const Text('今天做到了',
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(fontSize: 12)),
                      ),
              const Spacer(),
              TextButton(
                onPressed: active ? () => _showReview(g) : null,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('进度', style: TextStyle(fontSize: 12)),
              ),
              TextButton(
                onPressed: () => _endGoal(g),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(pending ? '撤回' : '结束',
                    style: TextStyle(
                        fontSize: 12, color: AppTokens.textSecondary)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 草案卡：这里看到的每一条，都是「点了才生效」的东西。
  Widget _draftCard() {
    final d = _draft!;
    final pending = _subjectType == 'child';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTokens.primary.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.assignment_turned_in_rounded,
                  size: 16, color: AppTokens.primary),
              const SizedBox(width: 6),
              const Text('草案 · 还没生效',
                  style: TextStyle(fontSize: 11.5, color: AppTokens.primary)),
              const Spacer(),
              Text(pending ? '要 $_subjectName 点头' : '你点了就开始',
                  style: const TextStyle(fontSize: 11, color: AppTokens.textSecondary)),
            ],
          ),
          const SizedBox(height: 8),
          Text(Safe.str(d['title'], '一个目标'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          if (Safe.str(d['why']).isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(Safe.str(d['why']),
                style: const TextStyle(fontSize: 12.5, color: AppTokens.textSecondary)),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _factChip(
                  '每天 ${Safe.asInt(d['daily_target'], 1)}${Safe.str(d['unit'], '次')}',
                  AppTokens.primary),
              _factChip('${Safe.asInt(d['period_days'], 7)} 天', AppTokens.primary),
              if (Safe.asInt(d['reward_score']) > 0)
                _factChip('${Safe.asInt(d['reward_score'])} 颗星', AppTokens.accent),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTokens.softBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Icon(Icons.today_rounded, size: 15, color: AppTokens.textSecondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('今天：${Safe.str(d['first_step'], '先做一次')}',
                      style: const TextStyle(fontSize: 12, height: 1.4)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: _committing ? null : _commitDraft,
                  child: Text(_committing
                      ? '正在建…'
                      : (pending ? '发给她/他确认' : '就按这个来')),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () {
                  // 带着这张草案继续聊，让它就地改，不要从零再问一遍
                  final keep = _draft;
                  setState(() => _draft = null);
                  _openBubble(current: keep);
                },
                child: const Text('再改改'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _factChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(text, style: TextStyle(fontSize: 11.5, color: color)),
    );
  }

  Widget _chatCard() {
    final name = Safe.str(_active?['name'], '教练');
    final target = _subjectType == 'user' ? '你自己' : _subjectName;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('跟小星说说',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('说出你想改的那件事，聊两句就能出一张草案——落库前你还能改。',
              style: const TextStyle(
                  fontSize: 11.5,
                  height: 1.5,
                  color: AppTokens.textSecondary)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final ex in [
                _subjectType == 'user' ? '晚上总是刷手机停不下来' : '他一写作业就磨蹭',
                _subjectType == 'user' ? '想每天动一动' : '想让他自己收拾书包',
              ])
                GestureDetector(
                  onTap: () => _openBubble(preset: ex),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppTokens.softBg,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                          color: AppTokens.primary.withOpacity(0.18)),
                    ),
                    child: Text(ex,
                        style: const TextStyle(
                            fontSize: 12, color: AppTokens.textPrimary)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppTokens.primary,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13)),
              ),
              onPressed: () => _openBubble(),
              icon: const Icon(Icons.auto_awesome_rounded, size: 18),
              label: Text('和“小星”聊聊，给$target定个目标',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '对话只在这一次里有效，退出就清掉；目标点了「就这么定」才会存下来。',
            style: TextStyle(
              fontSize: 10.5,
              height: 1.5,
              color: AppTokens.textSecondary.withOpacity(0.85),
            ),
          ),
        ],
      ),
    );
  }
}
