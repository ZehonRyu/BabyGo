import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/controllers/task_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/services/goal_service.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/utils/date_util.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/widgets/app_form_sheet.dart';
import 'package:babygo_front/widgets/app_text_field.dart';
import 'package:babygo_front/widgets/kid_decor.dart';

/// 孩子端日常打卡：只留「拍一张 + 说一句」。
/// 四类固定项已删除；历史记录照常显示，但不再作为可选类型。
class KidCheckView extends StatefulWidget {
  const KidCheckView({super.key});

  @override
  State<KidCheckView> createState() => _KidCheckViewState();
}

class _KidCheckViewState extends State<KidCheckView> {
  final ChildController _childController = Get.find();
  final TaskController _taskController = Get.find();
  final ApiService _api = Get.find();
  final GoalService _goalApi = Get.find();
  final TextEditingController _noteController = TextEditingController();

  List<dynamic> _goals = const [];
  int? _goalId;
  late Worker _childListener;
  late Worker _childrenListener;

  Map<String, dynamic>? _resolveChild() {
    final selected = _childController.selectedChild;
    if (selected.isNotEmpty && selected['id'] != null) {
      return Map<String, dynamic>.from(selected);
    }
    if (_childController.children.isNotEmpty) {
      return Map<String, dynamic>.from(_childController.children.first as Map);
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _childListener = ever(_childController.selectedChild, (_) => _loadAll());
    _childrenListener = ever(_childController.children, (_) {
      if (_taskController.checkRecords.isEmpty) _loadAll();
    });
    _loadAll();
  }

  Future<void> _loadAll() async {
    await _loadGoals();
    _loadRecords();
    if (mounted) setState(() {});
  }

  Future<void> _loadGoals() async {
    final child = _resolveChild();
    if (child == null) return;
    try {
      final data = await _goalApi.list(
        subjectType: 'child',
        subjectId: Safe.asInt(child['id'], -1),
      );
      final items = data['items'];
      var goals = items is List
          ? items
              .where((g) => Safe.str((g as Map)['status']) == 'active')
              .toList()
          : <dynamic>[];
      if (_goalId != null &&
          !goals.any((g) => Safe.asInt((g as Map)['id'], -1) == _goalId)) {
        _goalId = null;
      }
      _goals = goals;
    } catch (_) {
      _goals = const [];
    }
  }

  void _loadRecords() {
    final child = _resolveChild();
    if (child == null) return;
    _taskController.checkSubject = null;
    _taskController.fetchCheckRecords(Safe.asInt(child['id'], 0));
  }

  @override
  void dispose() {
    _noteController.dispose();
    _childListener.dispose();
    _childrenListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KidPageScaffold(
      title: '日常打卡',
      color: AppTokens.primary,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _evidenceCard(),
            const SizedBox(height: 20),
            const Text('最近打卡',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            _records(),
          ],
        ),
      ),
    );
  }

  Widget _evidenceCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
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
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppTokens.kidPrimary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.photo_camera_outlined,
                    color: AppTokens.kidPrimary),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('拍一张，说一句',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                    SizedBox(height: 2),
                    Text('AI 会看照片是不是真的做到了',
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
            height: 48,
            child: FilledButton.icon(
              onPressed: _openEvidenceSheet,
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('拍照打卡'),
              style: FilledButton.styleFrom(
                backgroundColor: AppTokens.kidPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '番茄钟证明不了的事才来这里；看不清的照片会交给爸爸妈妈确认。',
            style: TextStyle(
                fontSize: 11.5, color: AppTokens.textSecondary.withValues(alpha: 0.9)),
          ),
        ],
      ),
    );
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
    final child = _resolveChild();
    if (child == null) {
      Get.snackbar('请先添加儿童', '让爸爸妈妈先建好档案',
          snackPosition: SnackPosition.BOTTOM);
      return;
    }
    _noteController.clear();
    var goalId = _goalId;
    var kind = 'photo';
    String? photoUrl;
    var submitting = false;

    showAppFormSheet(
      context: context,
      title: '拍照打卡',
      subtitle: '照片要拍到事情真的做完了',
      icon: Icons.photo_camera_outlined,
      submitText: '交给 AI 看看',
      kidStyle: true,
      children: [
        StatefulBuilder(
          builder: (ctx, setLocal) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_goals.isNotEmpty) ...[
                  const Text('这是哪个目标？',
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
                const Text('拍什么', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: ['photo', 'selfie'].map((item) {
                    return ChoiceChip(
                      label: Text(item == 'photo' ? '事情的照片' : '自拍'),
                      selected: kind == item,
                      onSelected: (_) => setLocal(() => kind = item),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                AppTextField(
                  controller: _noteController,
                  label: '说一句',
                  hint: '例如：我把书桌收好了',
                  maxLines: 3,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final source = await _chooseSource(ctx);
                    if (source == null) return;
                    final picked = await ImagePicker().pickImage(
                      source: source,
                      imageQuality: 85,
                      maxWidth: 1600,
                    );
                    if (picked == null) return;
                    try {
                      final uploaded = await _api.uploadImage(picked.path);
                      final url = uploaded['url']?.toString() ?? '';
                      if (url.isEmpty) throw Exception('upload failed');
                      setLocal(() => photoUrl = url);
                    } catch (_) {
                      Get.snackbar('照片没传上去', '稍后再试一次',
                          snackPosition: SnackPosition.BOTTOM);
                    }
                  },
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: Text(photoUrl == null ? '添加照片（必需）' : '换一张'),
                ),
                if (photoUrl != null) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(photoUrl!,
                        height: 120, width: double.infinity, fit: BoxFit.cover),
                  ),
                ],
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
          Get.snackbar('还差照片', '没有照片 AI 看不出来',
              snackPosition: SnackPosition.BOTTOM);
          return false;
        }
        if (submitting) return false;
        submitting = true;
        try {
          final data = await _api.submitEvidence({
            'child_id': Safe.asInt(child['id'], 0),
            'subject_type': 'child',
            'subject_id': Safe.asInt(child['id'], 0),
            if (goalId != null && goalId! > 0) 'goal_id': goalId,
            'evidence_kind': kind,
            'image_urls': [photoUrl],
            'content': _noteController.text.trim(),
          });
          _goalId = goalId;
          _noteController.clear();
          _loadRecords();
          final review = Safe.asInt(data['review_status']);
          if (review == 1) {
            Get.snackbar('等爸爸妈妈确认', 'AI 看不清，先交给大人确认',
                snackPosition: SnackPosition.BOTTOM);
          } else if (review == 2) {
            Get.snackbar('做到啦！',
                '获得 ${Safe.asDouble(data['score_change'])} 颗星',
                snackPosition: SnackPosition.BOTTOM);
          } else {
            Get.snackbar('这次没算', Safe.str(data['ai_reason'], '再拍一张试试'),
                snackPosition: SnackPosition.BOTTOM);
          }
          return true;
        } catch (e) {
          Get.snackbar('没提交上', ApiService.serverMessage(e) ?? '稍后再试',
              snackPosition: SnackPosition.BOTTOM);
          return false;
        } finally {
          submitting = false;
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
    final ai = Safe.str(record['ai_status'], 'none');
    final review = Safe.asInt(record['review_status']);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(color: Color(0x0F1B2559), blurRadius: 12, offset: Offset(0, 3)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (images.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(Safe.str(images.first),
                  width: 52, height: 52, fit: BoxFit.cover),
            )
          else
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.history_rounded, color: Colors.grey),
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isEvidence ? '证据打卡 · ${_aiWord(ai)}' : Safe.str(record['check_type'], '打卡'),
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700),
                ),
                if (Safe.str(record['content']).isNotEmpty)
                  Text(Safe.str(record['content']),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12)),
                Text(DateUtil.formatDateTime(record['check_time']),
                    style: const TextStyle(
                        fontSize: 11, color: AppTokens.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            review == 1
                ? '待确认'
                : Safe.asDouble(record['score_change']) > 0
                    ? '+${Safe.asDouble(record['score_change'])}'
                    : '—',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: review == 1 ? Colors.orange : AppTokens.kidPrimary),
          ),
        ],
      ),
    );
  }

  String _aiWord(String ai) {
    switch (ai) {
      case 'pass':
        return '做到';
      case 'fail':
        return '没做到';
      case 'uncertain':
        return '不确定';
      default:
        return '历史';
    }
  }
}
