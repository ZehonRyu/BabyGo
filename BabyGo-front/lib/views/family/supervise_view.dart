import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/services/goal_service.dart';
import 'package:babygo_front/utils/date_util.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/widgets/app_text_field.dart';
import 'package:babygo_front/widgets/app_form_sheet.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/relation_ui.dart';

class SuperviseView extends StatefulWidget {
  @override
  _SuperviseViewState createState() => _SuperviseViewState();
}

class _SuperviseViewState extends State<SuperviseView> {
  final ApiService _api = Get.find();
  final GoalService _goalApi = Get.find();
  final ChildController _childController = Get.find();
  bool _loading = true;
  Map<String, dynamic>? _data;
  List<dynamic> _evidencePending = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await _api.getTodaySupervise();
      if (!mounted) return;
      setState(() => _data = data);
    } catch (e) {
      Get.snackbar('错误', '加载今日进展失败', snackPosition: SnackPosition.BOTTOM);
    }
    try {
      final evidence = await _api.getPendingEvidence();
      if (!mounted) return;
      setState(() => _evidencePending = evidence);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _review(int recordId, String action, {String? comment}) async {
    if (recordId < 0) return;
    try {
      await _api.reviewCheck(recordId, action, comment: comment);
      Get.snackbar('完成', action == 'approve' ? '已通过并发星' : '已拒绝', snackPosition: SnackPosition.BOTTOM);
      await _childController.fetchChildren();
      await _load();
    } catch (e) {
      Get.snackbar('错误', '操作失败', snackPosition: SnackPosition.BOTTOM);
    }
  }

  Future<void> _openAutoRewardSheet(int childId) async {
    if (childId <= 0) return;
    List<dynamic> goals = const [];
    try {
      final data = await _goalApi.list(
          subjectType: 'child', subjectId: childId);
      final items = data['items'];
      goals = items is List
          ? items
              .where((g) => Safe.str((g as Map)['status']) == 'active')
              .toList()
          : const [];
    } catch (_) {}

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('AI 自动发星',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Text('只对拍照证据生效；AI 判「做到」且置信度足够才发。时间币仍要真人发。',
                  style: TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
              const SizedBox(height: 10),
              if (goals.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: Text('还没有进行中的目标')),
                )
              else
                ...goals.map((raw) {
                  final goal = Map<String, dynamic>.from(raw as Map);
                  final id = Safe.asInt(goal['id'], -1);
                  var enabled = goal['ai_auto_reward'] == true;
                  return StatefulBuilder(
                    builder: (sheetCtx, setLocal) => SwitchListTile(
                      title: Text(Safe.str(goal['title'], '目标'),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('做到发 ${Safe.asInt(goal['reward_score'])} 星'),
                      value: enabled,
                      activeColor: RelationPalette.child,
                      onChanged: (v) async {
                        setLocal(() => enabled = v);
                        try {
                          await _api.setEvidenceAutoReward('goal', id, v);
                          Get.snackbar('已保存', v ? 'AI 可以自动发星了' : '已改回人工审核',
                              snackPosition: SnackPosition.BOTTOM);
                        } catch (_) {
                          setLocal(() => enabled = !v);
                          Get.snackbar('没保存上', '稍后再试',
                              snackPosition: SnackPosition.BOTTOM);
                        }
                      },
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _reviewEvidence(int recordId, String action) async {
    if (recordId < 0) return;
    try {
      await _api.reviewEvidence(recordId, action,
          comment: action == 'approve' ? '看到了，做到了' : '证据不够清楚');
      Get.snackbar('完成', action == 'approve' ? '已通过并发星' : '已拒绝',
          snackPosition: SnackPosition.BOTTOM);
      await _childController.fetchChildren();
      await _load();
    } catch (e) {
      Get.snackbar('错误', '审核失败', snackPosition: SnackPosition.BOTTOM);
    }
  }

  Future<void> _adjustScore(Map child) async {
    final deltaCtrl = TextEditingController(text: '1');
    final reasonCtrl = TextEditingController(text: '表现不错额外奖励');

    await showAppFormSheet(
      context: context,
      title: '调整星星',
      subtitle: '为 ${Safe.name(child)} 加星或扣星，会同步通知到孩子端',
      icon: Icons.stars_rounded,
      submitText: '确认调整',
      children: [
        StatefulBuilder(
          builder: (ctx, setLocal) {
            const quick = [5, 1, -1, -5];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '快捷选择',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: quick.map((v) {
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                            right: v == quick.last ? 0 : 8),
                        child: OutlinedButton(
                          onPressed: () => setLocal(
                              () => deltaCtrl.text = v.toString()),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(46),
                            foregroundColor:
                                v > 0 ? AppTokens.success : AppTokens.danger,
                            side: BorderSide(
                              color: (v > 0
                                      ? AppTokens.success
                                      : AppTokens.danger)
                                  .withOpacity(0.35),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            v > 0 ? '+$v' : '$v',
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            );
          },
        ),
        AppTextField(
          controller: deltaCtrl,
          label: '调整数值',
          hint: '正数加星，负数扣星',
          prefixIcon: Icons.exposure_rounded,
          keyboardType:
              const TextInputType.numberWithOptions(decimal: true, signed: true),
          textInputAction: TextInputAction.next,
        ),
        AppTextField(
          controller: reasonCtrl,
          label: '调整原因',
          hint: '例如：今天主动帮妈妈做家务',
          maxLines: 2,
          maxLength: 60,
          required: true,
        ),
      ],
      onSubmit: () async {
        final delta = double.tryParse(deltaCtrl.text.trim());
        final reason = reasonCtrl.text.trim();
        final childId = Safe.asInt(child['id'], -1);
        if (childId < 0 || delta == null || delta == 0) {
          Get.snackbar('数值不对', '请填写非 0 的调整值',
              snackPosition: SnackPosition.BOTTOM);
          return false;
        }
        if (reason.isEmpty) {
          Get.snackbar('请填写原因', '调整星星需要写明原因',
              snackPosition: SnackPosition.BOTTOM);
          return false;
        }
        try {
          await _api.adjustScore(childId, delta, reason);
          Get.snackbar('成功', '星星已调整', snackPosition: SnackPosition.BOTTOM);
          await _childController.fetchChildren();
          await _load();
          return true;
        } catch (e) {
          Get.snackbar('错误', '调整失败', snackPosition: SnackPosition.BOTTOM);
          return false;
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final boards = List<Map<String, dynamic>>.from(
      ((_data?['boards'] as List?) ?? []).map((e) => Safe.mapOf(e)),
    );
    return Scaffold(
      appBar: RelationAppBar(
        title: '今日进展',
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : boards.isEmpty
              ? Center(child: Text('还没有儿童，先去添加档案吧', style: TextStyle(color: Colors.grey)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_evidencePending.isNotEmpty) _evidenceSection(),
                      ...boards.map(_boardCard),
                    ],
                  ),
                ),
    );
  }

  Widget _boardCard(Map<String, dynamic> board) {
    final child = Safe.mapOf(board['child']);
    final plan = Safe.mapOf(board['plan']);
    final pending = List<Map<String, dynamic>>.from(
      ((board['pending'] as List?) ?? []).map((e) => Safe.mapOf(e)),
    );
    final todayRecords = List<Map<String, dynamic>>.from(
      ((board['today_records'] as List?) ?? []).map((e) => Safe.mapOf(e)),
    );
    final goal = Safe.asInt(plan['daily_goal'], 3);
    final progress = Safe.asInt(plan['goal_progress']);
    final todayTotal = Safe.asInt(plan['today_total']);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: RelationCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: RelationPalette.child.withValues(alpha: 0.12),
                  child: Text(Safe.initial(child),
                      style: const TextStyle(color: RelationPalette.child)),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(Safe.name(child), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      Text(
                        '可用 ${Safe.asDouble(child['available_score'])} 星 · 今日 $todayTotal 次打卡',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => _openAutoRewardSheet(Safe.asInt(child['id'], -1)),
                  child: const Text('AI 自动发星', style: TextStyle(fontSize: 12)),
                ),
                TextButton(onPressed: () => _adjustScore(child), child: const Text('调星')),
              ],
            ),
            SizedBox(height: 12),
            Text('今日目标 $progress / $goal', style: TextStyle(fontSize: 13)),
            SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: goal > 0 ? (progress / goal).clamp(0.0, 1.0) : 0,
                minHeight: 8,
                backgroundColor: Colors.grey[200],
                color: RelationPalette.child,
              ),
            ),
            if (pending.isNotEmpty) ...[
              SizedBox(height: 16),
              Text('待审核 (${pending.length})', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange[800])),
              ...pending.map(_pendingTile),
            ],
            if (todayRecords.isNotEmpty) ...[
              SizedBox(height: 12),
              Text('今日记录', style: TextStyle(fontWeight: FontWeight.bold)),
              ...todayRecords.take(5).map((r) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(Safe.str(r['check_type_label'] ?? r['check_type'], '打卡')),
                    subtitle: Text(Safe.str(r['content'], '无备注')),
                    trailing: Text(_statusLabel(r), style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                  )),
            ],
          ],
        ),
      ),
    );
  }

  Widget _evidenceSection() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: RelationCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.photo_camera_outlined,
                    size: 18, color: RelationPalette.child),
                const SizedBox(width: 8),
                Text('照片证据待审 (${_evidencePending.length})',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 10),
            ..._evidencePending
                .map((raw) => _evidenceTile(Map<String, dynamic>.from(raw as Map))),
          ],
        ),
      ),
    );
  }

  Widget _evidenceTile(Map<String, dynamic> r) {
    final images = List<dynamic>.from(
      r['image_urls'] is List ? r['image_urls'] : const [],
    );
    final ai = Safe.str(r['ai_status'], 'none');
    final aiWord = ai == 'pass'
        ? 'AI：做到'
        : ai == 'fail'
            ? 'AI：没做到'
            : 'AI：不确定';
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: RelationPalette.child.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (images.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(Safe.str(images.first),
                      width: 56, height: 56, fit: BoxFit.cover),
                ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$aiWord · 待发 ${Safe.asDouble(r['pending_score'])} 星',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (Safe.str(r['promise_text']).isNotEmpty)
                      Text(Safe.str(r['promise_text']),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11.5, color: AppTokens.textSecondary)),
                    if (Safe.str(r['ai_reason']).isNotEmpty)
                      Text(Safe.str(r['ai_reason']),
                          style: const TextStyle(
                              fontSize: 11.5, color: AppTokens.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () =>
                      _reviewEvidence(Safe.asInt(r['id'], -1), 'reject'),
                  child: const Text('没做到'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: () =>
                      _reviewEvidence(Safe.asInt(r['id'], -1), 'approve'),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: RelationPalette.child),
                  child: const Text('做到了'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _statusLabel(Map r) {
    final status = Safe.asInt(r['review_status']);
    if (status == 1) return '待审 +${Safe.asDouble(r['pending_score'])}';
    if (status == 2) return '已通过 +${Safe.asDouble(r['score_change'])}';
    if (status == 3) return '已拒绝';
    return '+${Safe.asDouble(r['score_change'])}';
  }

  Widget _pendingTile(Map<String, dynamic> r) {
    return Container(
      margin: EdgeInsets.only(top: 8),
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange[50],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${Safe.str(r['check_type_label'] ?? r['check_type'])} · 待发 ${Safe.asDouble(r['pending_score'])} 星',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          if (Safe.str(r['content']).isNotEmpty)
            Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(Safe.str(r['content']), style: TextStyle(fontSize: 13, color: Colors.grey[700])),
            ),
          if (r['check_time'] != null)
            Text(DateUtil.formatDateTime(r['check_time']), style: TextStyle(fontSize: 11, color: Colors.grey)),
          SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _review(Safe.asInt(r['id'], -1), 'reject', comment: '再接再厉'),
                  child: Text('拒绝'),
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => _review(Safe.asInt(r['id'], -1), 'approve', comment: '真棒！'),
                  style: ElevatedButton.styleFrom(backgroundColor: RelationPalette.child),
                  child: Text('通过'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
