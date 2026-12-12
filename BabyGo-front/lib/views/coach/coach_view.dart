import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/services/coach_service.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/relation_ui.dart';

/// AI 教练：一个人的自律也能有「有人在看着」的感觉。
///
/// 三条能做的：聊天、安排今天的事、判定做到没做到。
/// 两条不能做的：**不发时间币**、不能撤销真人对你的约束。
/// 所以这里的奖励只有勋章和称号；兑换靠自己的专注产出，还要过 24 小时冷静期。
class CoachView extends StatefulWidget {
  const CoachView({super.key});

  @override
  State<CoachView> createState() => _CoachViewState();
}

class _CoachViewState extends State<CoachView> {
  final CoachService _service = Get.find();
  Map<String, dynamic> _profile = {};
  final List<Map<String, String>> _messages = [];
  final TextEditingController _input = TextEditingController();
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await _service.profile();
      if (!mounted) return;
      setState(() {
        _profile = data;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, dynamic> get _quota =>
      (_profile['quota'] as Map?)?.cast<String, dynamic>() ?? {};
  Map<String, dynamic> get _today =>
      (_profile['today'] as Map?)?.cast<String, dynamic>() ?? {};
  List<dynamic> get _plans => (_today['plans'] as List?) ?? const [];
  List<dynamic> get _badges => (_profile['badges'] as List?) ?? const [];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTokens.softBg,
      appBar: const RelationAppBar(title: '教练'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  _header(),
                  const SizedBox(height: 14),
                  _todayCard(),
                  const SizedBox(height: 14),
                  _quotaCard(),
                  const SizedBox(height: 14),
                  _chatCard(),
                ],
              ),
            ),
    );
  }

  Widget _header() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTokens.primary, Color(0xFF7B6BFF)],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(color: Color(0x0F1B2559), blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.psychology_rounded, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${_profile['title'] ?? '见习'}教练',
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white)),
                  const SizedBox(height: 3),
                  Text('连续 ${_profile['streak_days'] ?? 0} 天',
                      style: const TextStyle(fontSize: 12, color: Colors.white70)),
                ],
              ),
              const Spacer(),
              Text('Lv.${_profile['level'] ?? 1}',
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white)),
            ],
          ),
          if (_badges.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _badges.map((b) {
                final badge = Map<String, dynamic>.from(b as Map);
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.military_tech_rounded,
                          size: 14, color: Colors.white),
                      const SizedBox(width: 5),
                      Text('${badge['title']}',
                          style: const TextStyle(fontSize: 11.5, color: Colors.white)),
                    ],
                  ),
                );
              }).toList(),
            ),
          ] else ...[
            const SizedBox(height: 10),
            const Text('连着做三天，就有第一枚勋章',
                style: TextStyle(fontSize: 11.5, color: Colors.white70)),
          ],
        ],
      ),
    );
  }

  Widget _todayCard() {
    final done = _today['done_count'] ?? 0;
    return _card(
      title: '今天的事',
      trailing: TextButton.icon(
        onPressed: _addPlan,
        icon: const Icon(Icons.add, size: 18),
        label: const Text('加一件'),
      ),
      child: Column(
        children: [
          if (_plans.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('还没安排。今天挑一件必须做完的。',
                    style: TextStyle(fontSize: 13, color: AppTokens.textSecondary)),
              ),
            ),
          ..._plans.map((p) {
            final plan = Map<String, dynamic>.from(p as Map);
            final isDone = plan['done'] == true;
            return CheckboxListTile(
              value: isDone,
              onChanged: (_) => _toggle(plan),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text('${plan['title']}',
                  style: TextStyle(
                    fontSize: 14,
                    decoration: isDone ? TextDecoration.lineThrough : null,
                    color: isDone ? AppTokens.textSecondary : AppTokens.textPrimary,
                  )),
            );
          }),
          if (_plans.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Text('完成 $done / ${_plans.length}',
                  style: const TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
            ),
        ],
      ),
    );
  }

  Widget _quotaCard() {
    final earned = _quota['earned_minutes'] ?? 0;
    final used = _quota['used_minutes'] ?? 0;
    final available = _quota['available_minutes'] ?? 0;
    final cooling = (_profile['cooling'] as Map?)?.cast<String, dynamic>();

    return _card(
      title: '今天的娱乐额度',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('$available',
                  style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700)),
              const SizedBox(width: 4),
              const Text('分钟', style: TextStyle(fontSize: 13, color: AppTokens.textSecondary)),
              const Spacer(),
              Text('攒了 $earned · 用了 $used',
                  style: const TextStyle(fontSize: 11.5, color: AppTokens.textSecondary)),
            ],
          ),
          const SizedBox(height: 6),
          const Text('专注和做完的事都算额度。这是你自己挣的，不是谁给的。',
              style: TextStyle(fontSize: 11.5, color: AppTokens.textSecondary)),
          const SizedBox(height: 12),
          if (cooling != null)
            _coolingRow(cooling)
          else
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: available <= 0 ? null : _requestRedeem,
                child: const Text('兑换一点娱乐时间'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _coolingRow(Map<String, dynamic> cooling) {
    final until = DateTime.tryParse('${cooling['until']}');
    final left = until == null ? 0 : until.difference(DateTime.now()).inHours;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFFE7B0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('在冷静期里：还想换 ${cooling['minutes']} 分钟吗？',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('还要等 $left 小时。冷却完还想换，再点确认。',
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF7A5200))),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton(
                onPressed: () async {
                  await _service.cancelRedeem(cooling['id'] is int
                      ? cooling['id'] as int
                      : int.parse('${cooling['id']}'));
                  await _load();
                },
                child: const Text('算了'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () async {
                  try {
                    await _service.confirmRedeem(cooling['id'] is int
                        ? cooling['id'] as int
                        : int.parse('${cooling['id']}'));
                    await _load();
                    Get.snackbar('批了', '别超时，玩完回来',
                        snackPosition: SnackPosition.BOTTOM);
                  } catch (_) {
                    Get.snackbar('还不能批', '冷静期没到',
                        snackPosition: SnackPosition.BOTTOM);
                  }
                },
                child: const Text('确认'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chatCard() {
    return _card(
      title: '和教练说一句',
      child: Column(
        children: [
          if (_messages.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('「今天不想动」也可以是开场白。',
                    style: TextStyle(fontSize: 13, color: AppTokens.textSecondary)),
              ),
            ),
          ..._messages.map((m) {
            final mine = m['role'] == 'me';
            return Align(
              alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                constraints: const BoxConstraints(maxWidth: 280),
                decoration: BoxDecoration(
                  color: mine ? AppTokens.primary.withOpacity(0.1) : const Color(0xFFF3F5FA),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text('${m['text']}',
                    style: const TextStyle(fontSize: 13, height: 1.5)),
              ),
            );
          }),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  decoration: const InputDecoration(
                    hintText: '说点什么…',
                    isDense: true,
                  ),
                  onSubmitted: (_) => _send(),
                ),
              ),
              IconButton(
                onPressed: _sending ? null : _send,
                icon: _sending
                    ? const SizedBox(
                        width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _card({required String title, Widget? trailing, required Widget child}) {
    return RelationCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RelationSectionTitle(title: title, action: trailing),
          child,
        ],
      ),
    );
  }

  Future<void> _addPlan() async {
    final ctrl = TextEditingController();
    final title = await Get.dialog<String>(AlertDialog(
      title: const Text('加一件今天的事'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLength: 30,
        decoration: const InputDecoration(hintText: '越小越好，比如「写完那 300 字」'),
      ),
      actions: [
        TextButton(onPressed: () => Get.back(), child: const Text('取消')),
        FilledButton(
            onPressed: () => Get.back(result: ctrl.text.trim()),
            child: const Text('加上')),
      ],
    ));
    if (title == null || title.isEmpty) return;
    try {
      await _service.addPlan(title);
      await _load();
    } catch (_) {
      Get.snackbar('加不上', '今天已经有 5 件了，先做完再说',
          snackPosition: SnackPosition.BOTTOM);
    }
  }

  Future<void> _toggle(Map<String, dynamic> plan) async {
    try {
      await _service.togglePlan(
          plan['id'] is int ? plan['id'] as int : int.parse('${plan['id']}'));
      await _load();
    } catch (_) {}
  }

  Future<void> _requestRedeem() async {
    final ctrl = TextEditingController(text: '20');
    final ok = await Get.dialog<bool>(AlertDialog(
      title: const Text('兑换娱乐时间'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: ctrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: '多少分钟'),
          ),
          const SizedBox(height: 10),
          const Text('要等 24 小时才生效。这期间你要是改主意，随时能撤。',
              style: TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Get.back(result: false), child: const Text('算了')),
        FilledButton(onPressed: () => Get.back(result: true), child: const Text('申请')),
      ],
    ));
    if (ok != true) return;
    final minutes = int.tryParse(ctrl.text.trim()) ?? 0;
    if (minutes <= 0) return;
    try {
      await _service.requestRedeem(minutes);
      await _load();
    } catch (_) {
      Get.snackbar('额度不够', '先专注或者做完一件事，额度才涨',
          snackPosition: SnackPosition.BOTTOM);
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() {
      _messages.add({'role': 'me', 'text': text});
      _input.clear();
      _sending = true;
    });
    try {
      final data = await _service.chat(text);
      if (!mounted) return;
      setState(() {
        _messages.add({'role': 'coach', 'text': '${data['reply'] ?? ''}'});
        _sending = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messages.add({'role': 'coach', 'text': '我现在连不上，等会儿再说。'});
        _sending = false;
      });
    }
  }
}
