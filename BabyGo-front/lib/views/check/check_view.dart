import 'package:flutter/material.dart';
import 'package:babygo_front/controllers/bond_controller.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/controllers/task_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/services/goal_service.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/utils/date_util.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/widgets/app_back_button.dart';
import 'package:babygo_front/widgets/app_form_sheet.dart';
import 'package:babygo_front/widgets/app_text_field.dart';
import 'package:babygo_front/widgets/child_dropdown.dart';
import 'package:babygo_front/widgets/relation_ui.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';

/// 日常打卡：删掉四类固定项，只留「证据打卡」。
///
/// 能靠番茄钟确认的回番茄钟；这里只处理「需要拿照片/自拍证明」的事。
/// AI 给判定，有监督者时由真人最终拍板（监督者也可按目标/约定授权 AI 自动发星）。
class CheckView extends StatefulWidget {
  const CheckView({super.key});

  @override
  State<CheckView> createState() => _CheckViewState();
}

class _CheckViewState extends State<CheckView> {
  final ApiService _api = Get.find();
  final GoalService _goalApi = Get.find();
  final TaskController _taskController = Get.find();
  final ChildController _childController = Get.find();
  final BondController _bond = Get.find();
  final TextEditingController _noteController = TextEditingController();

  bool _forSelf = true;
  List<dynamic> _goals = const [];
  List<dynamic> _commitments = const [];
  int? _goalId;
  int? _commitmentId;
  late Worker _childListener;

  Map<String, dynamic> get _subject {
    if (_forSelf) return const {'subject_type': 'user'};
    final id = Safe.asInt(
      _childController.selectedChild['id'] ??
          (_childController.children.isNotEmpty
              ? _childController.children[0]['id']
              : null),
      -1,
    );
    return {'subject_type': 'child', 'subject_id': id};
  }

  @override
  void initState() {
    super.initState();
    final args = Get.arguments;
    if (args is Map) {
      _forSelf = Safe.str(args['subject_type'], 'user') != 'child';
      _goalId = args['goal_id'] == null ? null : Safe.asInt(args['goal_id'], -1);
      if (_goalId != null && _goalId! < 0) _goalId = null;
    }
    _childListener = ever(_childController.selectedChild, (_) {
      if (!_forSelf) _loadAll();
    });
    _init();
  }

  Future<void> _init() async {
    if (_childController.children.isEmpty) {
      try {
        await _childController.fetchChildren();
      } catch (_) {}
    }
    _loadAll();
  }

  Future<void> _loadAll() async {
    await Future.wait([_loadGoals(), _loadCommitments()]);
    _loadRecords();
    if (mounted) setState(() {});
  }

  Future<void> _loadGoals() async {
    try {
      final subject = _subject;
      final rawId = Safe.asInt(subject['subject_id'], -1);
      final data = await _goalApi.list(
        subjectType: Safe.str(subject['subject_type'], 'user'),
        subjectId: rawId > 0 ? rawId : null,
      );
      final items = data['items'];
      var goals = items is List
          ? items.where((g) => Safe.str((g as Map)['status']) == 'active').toList()
          : <dynamic>[];
      if (_goalId != null && !goals.any((g) => Safe.asInt((g as Map)['id'], -1) == _goalId)) {
        _goalId = null;
      }
      _goals = goals;
    } catch (_) {
      _goals = const [];
    }
  }

  Future<void> _loadCommitments() async {
    try {
      if (_bond.bonds.isEmpty) await _bond.refreshBonds();
      _commitments = _bond.commitments
          .where((c) => Safe.str((c as Map)['status']) == 'active')
          .toList();
      if (_commitmentId != null &&
          !_commitments.any((c) => Safe.asInt((c as Map)['id'], -1) == _commitmentId)) {
        _commitmentId = null;
      }
    } catch (_) {
      _commitments = const [];
    }
  }

  void _loadRecords() {
    final subject = _subject;
    _taskController.checkSubject = subject;
    _taskController.fetchCheckRecords(
      Safe.asInt(subject['subject_id'], 0) > 0 ? subject['subject_id'] : 0,
      subject: subject,
    );
  }

  @override
  void dispose() {
    _childListener.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('日常打卡'),
        backgroundColor: AppTokens.primary,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _subjectCard(),
            const SizedBox(height: 16),
            _evidenceCard(),
            const SizedBox(height: 20),
            Row(
              children: const [
                Text('最近打卡',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 10),
            _records(),
          ],
        ),
      ),
    );
  }

  Widget _subjectCard() {
    return RelationCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('这次为谁记',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('我自己'),
                selected: _forSelf,
                onSelected: (_) => _switchSubject(true),
              ),
              ChoiceChip(
                label: const Text('孩子'),
                selected: !_forSelf,
                onSelected: (_) => _switchSubject(false),
              ),
            ],
          ),
          if (!_forSelf) ...[
            const SizedBox(height: 10),
            ChildDropdown(
              controller: _childController,
              onChanged: (_) => _loadAll(),
            ),
          ] else
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text('自己的记录只给自己看，奖励记虚拟星，不发时间币。',
                  style: TextStyle(fontSize: 11.5, color: AppTokens.textSecondary)),
            ),
        ],
      ),
    );
  }

  Widget _evidenceCard() {
    return RelationCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppTokens.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.photo_camera_outlined,
                    color: AppTokens.primary),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('拍照打卡',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    SizedBox(height: 2),
                    Text('拍一张照片或自拍，AI 对照承诺判断有没有做到',
                        style: TextStyle(
                            fontSize: 12, color: AppTokens.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton.icon(
              onPressed: _openEvidenceSheet,
              icon: const Icon(Icons.add_a_photo_outlined, size: 19),
              label: const Text('拍一张，说一句'),
              style: FilledButton.styleFrom(
                backgroundColor: AppTokens.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '仅靠番茄钟证明不了的事才走这里；能靠时长确认的目标仍要去番茄钟。',
            style: TextStyle(
                fontSize: 11.5, color: AppTokens.textSecondary.withValues(alpha: 0.9)),
          ),
        ],
      ),
    );
  }

  void _switchSubject(bool self) {
    setState(() => _forSelf = self);
    _goalId = null;
    _commitmentId = null;
    _loadAll();
  }

  Future<String?> _pickPhoto(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (picked == null) return null;
      final uploaded = await _api.uploadImage(picked.path);
      final url = uploaded['url']?.toString() ?? '';
      if (url.isEmpty) {
        Get.snackbar('提示', '图片暂时不能上传，请稍后再试',
            snackPosition: SnackPosition.BOTTOM);
        return null;
      }
      return url;
    } catch (_) {
      Get.snackbar('提示', '图片暂时不能上传，请稍后再试',
          snackPosition: SnackPosition.BOTTOM);
      return null;
    }
  }

  Future<ImageSource?> _chooseSource(BuildContext ctx) {
    return showModalBottomSheet<ImageSource>(
      context: ctx,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('拍照 / 自拍'),
              onTap: () => Navigator.pop(sheet, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('从相册选'),
              onTap: () => Navigator.pop(sheet, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  void _openEvidenceSheet() {
    _noteController.clear();
    var goalId = _goalId;
    var commitmentId = _commitmentId;
    var kind = 'photo';
    String? photoUrl;
    var submitting = false;

    showAppFormSheet(
      context: context,
      title: '拍照打卡',
      subtitle: 'AI 只看得懂照片里的证据，看不清就转给监督者',
      icon: Icons.photo_camera_outlined,
      submitText: '提交判定',
      children: [
        StatefulBuilder(
          builder: (ctx, setLocal) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_goals.isNotEmpty) ...[
                  const Text('关联目标（可选）',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int?>(
                    value: goalId,
                    isExpanded: true,
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                    items: [
                      const DropdownMenuItem<int?>(
                          value: null, child: Text('不关联目标')),
                      ..._goals.map((g) => DropdownMenuItem<int?>(
                            value: Safe.asInt((g as Map)['id'], -1),
                            child: Text(Safe.str(g['title'], '目标'),
                                overflow: TextOverflow.ellipsis),
                          )),
                    ],
                    onChanged: (v) => setLocal(() => goalId = v),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_commitments.isNotEmpty) ...[
                  const Text('关联关系约定（可选）',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int?>(
                    value: commitmentId,
                    isExpanded: true,
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                    items: [
                      const DropdownMenuItem<int?>(
                          value: null, child: Text('不关联约定')),
                      ..._commitments.map((c) => DropdownMenuItem<int?>(
                            value: Safe.asInt((c as Map)['id'], -1),
                            child: Text(Safe.str(c['title'], '约定'),
                                overflow: TextOverflow.ellipsis),
                          )),
                    ],
                    onChanged: (v) => setLocal(() => commitmentId = v),
                  ),
                  const SizedBox(height: 12),
                ],
                const Text('证据类型', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: ['photo', 'selfie'].map((item) {
                    return ChoiceChip(
                      label: Text(item == 'photo' ? '照片' : '自拍'),
                      selected: kind == item,
                      onSelected: (_) => setLocal(() => kind = item),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                AppTextField(
                  controller: _noteController,
                  label: '一句话说明',
                  hint: '例如：书桌已经收好了',
                  maxLines: 3,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final source = await _chooseSource(ctx);
                    if (source == null) return;
                    final url = await _pickPhoto(source);
                    if (url != null) setLocal(() => photoUrl = url);
                  },
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: Text(photoUrl == null ? '添加照片（必需）' : '换一张照片'),
                ),
                if (photoUrl != null) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(photoUrl!,
                        height: 120, width: double.infinity, fit: BoxFit.cover),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  kind == 'selfie'
                      ? '自拍只在承诺本身就是「到场 / 出门 / 出镜」时才算证据。'
                      : '照片要直接拍到承诺动作已经完成，拍到相关物品不算。',
                  style: const TextStyle(fontSize: 11.5, color: AppTokens.textSecondary),
                ),
                if (submitting)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
              ],
            );
          },
        ),
      ],
      onSubmit: () async {
        if (photoUrl == null || photoUrl!.isEmpty) {
          Get.snackbar('还差照片', '没有照片 AI 判不了，也拿不到奖励',
              snackPosition: SnackPosition.BOTTOM);
          return false;
        }
        if (submitting) return false;
        setSubmitting(bool v) {
          // showAppFormSheet 的按钮不随 StatefulBuilder 重建，这里只做防重复提交
          submitting = v;
        }

        setSubmitting(true);
        try {
          final subject = _subject;
          final subjectId = Safe.asInt(subject['subject_id'], -1);
          if (Safe.str(subject['subject_type']) == 'child' && subjectId < 0) {
            Get.snackbar('请先选择孩子', '选好孩子再打卡',
                snackPosition: SnackPosition.BOTTOM);
            return false;
          }
          final data = await _api.submitEvidence({
            'subject_type': subject['subject_type'],
            if (subjectId > 0) 'subject_id': subjectId,
            if (goalId != null && goalId! > 0) 'goal_id': goalId,
            if (commitmentId != null && commitmentId! > 0)
              'commitment_id': commitmentId,
            'evidence_kind': kind,
            'image_urls': [photoUrl],
            'content': _noteController.text.trim(),
          });
          _goalId = goalId;
          _commitmentId = commitmentId;
          _noteController.clear();
          _loadRecords();
          final review = Safe.asInt(data['review_status']);
          final ai = Safe.str(data['ai_status']);
          String title, message;
          if (review == 1) {
            title = '已提交';
            message = 'AI 判定：${_aiWord(ai)}。等监督者确认后再发星。';
          } else if (review == 2) {
            final auto = data['auto_reward'] == true;
            title = auto ? 'AI 已自动发星' : '判定通过';
            message = '获得 ${Safe.asDouble(data['score_change'])} 颗星。';
          } else {
            title = '这次没算完成';
            message = Safe.str(data['ai_reason'], 'AI 没看到足够证据');
          }
          Get.snackbar(title, message, snackPosition: SnackPosition.BOTTOM);
          return true;
        } catch (e) {
          Get.snackbar('提交失败', ApiService.serverMessage(e) ?? '稍后再试',
              snackPosition: SnackPosition.BOTTOM);
          return false;
        } finally {
          setSubmitting(false);
        }
      },
    );
  }

  Widget _records() {
    return Obx(() {
      final records = _taskController.checkRecords;
      if (records.isEmpty) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: Text('还没有打卡记录',
                style: TextStyle(color: AppTokens.textSecondary)),
          ),
        );
      }
      return Column(
        children: records
            .map((raw) => _recordTile(Map<String, dynamic>.from(raw as Map)))
            .toList(),
      );
    });
  }

  Widget _recordTile(Map<String, dynamic> record) {
    final images = List<dynamic>.from(
      record['image_urls'] is List ? record['image_urls'] : const [],
    );
    final isEvidence = Safe.str(record['check_type']) == 'evidence';
    final review = Safe.asInt(record['review_status']);
    final ai = Safe.str(record['ai_status'], 'none');

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: RelationCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (images.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(
                  Safe.str(images.first),
                  width: 58,
                  height: 58,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    width: 58,
                    height: 58,
                    color: Colors.grey.shade200,
                    child: const Icon(Icons.image_not_supported_outlined),
                  ),
                ),
              )
            else
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.history_rounded, color: Colors.grey),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isEvidence
                        ? '证据打卡 · ${_aiWord(ai)}'
                        : Safe.str(record['check_type'], '打卡'),
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  if (isEvidence && Safe.str(record['ai_reason']).isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(Safe.str(record['ai_reason']),
                        style: const TextStyle(
                            fontSize: 11.5, color: AppTokens.textSecondary)),
                  ],
                  if (Safe.str(record['content']).isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(Safe.str(record['content']),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12)),
                  ],
                  const SizedBox(height: 2),
                  Text(DateUtil.formatDateTime(record['check_time']),
                      style: const TextStyle(
                          fontSize: 11, color: AppTokens.textSecondary)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(_rewardLabel(record, review),
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _rewardColor(review)),
            ),
          ],
        ),
      ),
    );
  }

  String _aiWord(String ai) {
    switch (ai) {
      case 'pass':
        return 'AI 判做到';
      case 'fail':
        return 'AI 判没做到';
      case 'uncertain':
        return 'AI 不确定';
      default:
        return '历史记录';
    }
  }

  String _rewardLabel(Map<String, dynamic> record, int review) {
    final score = Safe.asDouble(record['score_change']);
    final pending = Safe.asDouble(record['pending_score']);
    if (review == 1) {
      return pending > 0 ? '待审 +$pending' : '待审';
    }
    if (review == 3) return '未发星';
    if (score > 0) return '+$score';
    return '0';
  }

  Color _rewardColor(int review) {
    if (review == 1) return Colors.orange;
    if (review == 3) return Colors.grey;
    return AppTokens.success;
  }
}
