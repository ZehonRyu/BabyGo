import 'package:flutter/material.dart';
import 'package:babygo_front/widgets/app_back_button.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/task_controller.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/utils/date_util.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/widgets/child_dropdown.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/app_form_sheet.dart';
import 'package:babygo_front/widgets/app_text_field.dart';
import 'package:image_picker/image_picker.dart';
import 'package:babygo_front/services/api_service.dart';

class CheckView extends StatefulWidget {
  @override
  _CheckViewState createState() => _CheckViewState();
}

class _CheckViewState extends State<CheckView> {
  final TaskController _taskController = Get.find();
  final ChildController _childController = Get.find();
  final TextEditingController _contentController = TextEditingController();
  late Worker _childListener;

  @override
  void initState() {
    super.initState();
    _taskController.fetchCheckRewardConfigs();
    _childListener = ever(_childController.selectedChild, (_) => _loadCheckRecords());
    _initData();
  }

  Future<void> _initData() async {
    if (_childController.children.isEmpty) {
      await _childController.fetchChildren();
    }
    _loadCheckRecords();
  }

  void _loadCheckRecords() {
    final id = Safe.asInt(
      _childController.selectedChild['id'] ??
          (_childController.children.isNotEmpty ? _childController.children[0]['id'] : null),
      -1,
    );
    if (id >= 0) {
      _taskController.fetchCheckRecords(id);
    }
  }

  @override
  void dispose() {
    _childListener.dispose();
    _contentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('日常打卡'),
        backgroundColor: AppTokens.primary,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            Card(
              elevation: 4,
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text('选择儿童', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    SizedBox(height: 10),
                    ChildDropdown(
                      controller: _childController,
                      onChanged: (_) => _loadCheckRecords(),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 20),
            GridView.builder(
              shrinkWrap: true,
              physics: NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 1.5,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemCount: _checkTypes.length,
              itemBuilder: (context, index) {
                final type = _checkTypes[index];
                return Card(
                  elevation: 3,
                  child: InkWell(
                    onTap: () => _createCheckRecord(type['type'] as String),
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(type['icon'] as IconData, size: 32, color: type['color'] as Color),
                          SizedBox(height: 8),
                          Text(type['label'] as String, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            SizedBox(height: 20),
            Text('最近打卡记录', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            SizedBox(height: 10),
            Obx(() {
              if (_taskController.checkRecords.isEmpty) {
                return Center(child: Text('暂无打卡记录', style: TextStyle(color: Colors.grey[500])));
              }
              return ListView.builder(
                shrinkWrap: true,
                physics: NeverScrollableScrollPhysics(),
                itemCount: _taskController.checkRecords.length,
                itemBuilder: (context, index) {
                  final record = Safe.mapOf(_taskController.checkRecords[index]);
                  final type = Safe.str(record['check_type']);
                  final score = Safe.asDouble(record['score_change']);
                  final pending = Safe.asDouble(record['pending_score']);
                  final review = Safe.asInt(record['review_status']);
                  String trailing;
                  Color trailingColor;
                  if (review == 1) {
                    trailing = '待审 +$pending';
                    trailingColor = Colors.orange;
                  } else if (score > 0) {
                    trailing = '+$score';
                    trailingColor = Colors.green;
                  } else if (review == 3) {
                    trailing = '已拒绝';
                    trailingColor = Colors.red;
                  } else {
                    trailing = '$score';
                    trailingColor = Colors.grey;
                  }
                  return Card(
                    margin: EdgeInsets.symmetric(vertical: 5),
                    child: ListTile(
                      leading: Icon(_getCheckIcon(type), color: _getCheckColor(type)),
                      title: Text(_getCheckTypeName(type)),
                      subtitle: Text(
                        [
                          if (Safe.str(record['content']).isNotEmpty) Safe.str(record['content']),
                          DateUtil.formatDateTime(record['check_time']),
                        ].join('\n'),
                      ),
                      trailing: Text(trailing, style: TextStyle(color: trailingColor, fontWeight: FontWeight.w600)),
                    ),
                  );
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  final List<Map<String, dynamic>> _checkTypes = [
    {'type': 'homework', 'label': '作业专注', 'icon': Icons.book, 'color': AppTokens.primary},
    {'type': 'snack', 'label': '零食记录', 'icon': Icons.fastfood, 'color': Color(0xFFf5576c)},
    {'type': 'mood', 'label': '情绪打卡', 'icon': Icons.sentiment_satisfied, 'color': Color(0xFF4facfe)},
    {'type': 'companion', 'label': '亲子陪伴', 'icon': Icons.family_restroom, 'color': Color(0xFF43e97b)},
  ];

  IconData _getCheckIcon(String type) {
    switch (type) {
      case 'homework': return Icons.book;
      case 'snack': return Icons.fastfood;
      case 'mood': return Icons.sentiment_satisfied;
      case 'companion': return Icons.family_restroom;
      default: return Icons.check_circle;
    }
  }

  Color _getCheckColor(String type) {
    switch (type) {
      case 'homework': return AppTokens.primary;
      case 'snack': return Color(0xFFf5576c);
      case 'mood': return Color(0xFF4facfe);
      case 'companion': return Color(0xFF43e97b);
      default: return Colors.grey;
    }
  }

  String _getCheckTypeName(String type) {
    switch (type) {
      case 'homework': return '作业专注';
      case 'snack': return '零食记录';
      case 'mood': return '情绪打卡';
      case 'companion': return '亲子陪伴';
      default: return type.isEmpty ? '打卡' : type;
    }
  }

  Future<String?> _pickAndUploadPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (picked == null) return null;
      final uploaded = await Get.find<ApiService>().uploadImage(picked.path);
      final url = uploaded['url']?.toString() ?? '';
      if (url.isEmpty) {
        Get.snackbar('提示', '图片暂时不能上传，请稍后再试或先只填文字',
            snackPosition: SnackPosition.BOTTOM);
        return null;
      }
      if (uploaded['preview_only'] == true) {
        Get.snackbar('已保存预览', '当前是本地预览上传，正式对象存储尚未配置',
            snackPosition: SnackPosition.BOTTOM);
      }
      return url;
    } catch (_) {
      Get.snackbar('提示', '图片暂时不能上传，请稍后再试或先只填文字',
          snackPosition: SnackPosition.BOTTOM);
      return null;
    }
  }

  Future<void> _createCheckRecord(String checkType) async {
    final childId = Safe.asInt(_childController.selectedChild['id'], -1);
    if (childId < 0) {
      Get.snackbar('提示', '请先添加儿童', snackPosition: SnackPosition.BOTTOM);
      return;
    }

    double rewardScore = 0;
    for (final config in _taskController.checkRewardConfigs) {
      if (config['check_type'] == checkType) {
        rewardScore = Safe.asDouble(config['reward_score']);
        break;
      }
    }

    _contentController.clear();
    String? snackCategory;
    TimeOfDay? snackTime;
    String? companionType;
    int? companionMinutes;
    int? taskId;
    String? photoUrl;

    if (checkType == 'homework') {
      await _taskController.fetchTasks(childId);
    }

    showAppFormSheet(
      context: context,
      title: _getCheckTypeName(checkType),
      subtitle: rewardScore > 0 ? '完成可获得 $rewardScore 颗星星' : '填写后确认才会记上一笔',
      icon: _getCheckIcon(checkType),
      submitText: '确认打卡',
      children: [
        StatefulBuilder(
          builder: (ctx, setLocal) {
            final tasks = _taskController.tasks;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (checkType == 'homework' && tasks.isNotEmpty) ...[
                  DropdownButtonFormField<int?>(
                    value: taskId,
                    isExpanded: true,
                    hint: const Text('关联任务（可选）'),
                    items: [
                      const DropdownMenuItem<int?>(
                          value: null, child: Text('不关联具体任务')),
                      ...tasks.map((t) => DropdownMenuItem<int?>(
                            value: Safe.asInt(t['id'], -1),
                            child: Text(Safe.str(t['task_name'], '任务')),
                          )),
                    ],
                    onChanged: (v) => setLocal(() => taskId = v),
                    decoration:
                        const InputDecoration(border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                ],
                if (checkType == 'snack') ...[
                  const Text('零食分类', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: ['水果', '奶制品', '坚果', '饼干', '糖果', '其他']
                        .map((item) => ChoiceChip(
                              label: Text(item),
                              selected: snackCategory == item,
                              onSelected: (_) =>
                                  setLocal(() => snackCategory = item),
                            ))
                        .toList(),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('食用时间'),
                    subtitle: Text(snackTime == null
                        ? '可选'
                        : snackTime!.format(ctx)),
                    trailing: const Icon(Icons.schedule_outlined),
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: ctx,
                        initialTime: snackTime ?? TimeOfDay.now(),
                      );
                      if (picked != null) setLocal(() => snackTime = picked);
                    },
                  ),
                ],
                if (checkType == 'companion') ...[
                  const Text('陪伴类型', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: ['一起玩', '一起读书', '户外散步', '聊天谈心', '其他']
                        .map((item) => ChoiceChip(
                              label: Text(item),
                              selected: companionType == item,
                              onSelected: (_) =>
                                  setLocal(() => companionType = item),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 8),
                  const Text('陪伴时长', style: TextStyle(fontWeight: FontWeight.w700)),
                  Wrap(
                    spacing: 8,
                    children: [10, 20, 30, 45, 60]
                        .map((m) => ChoiceChip(
                              label: Text('$m 分钟'),
                              selected: companionMinutes == m,
                              onSelected: (_) =>
                                  setLocal(() => companionMinutes = m),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 12),
                ],
                AppTextField(
                  controller: _contentController,
                  label: '备注（可选）',
                  hint: '今天完成了什么？',
                  maxLines: 3,
                  textInputAction: TextInputAction.done,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final url = await _pickAndUploadPhoto();
                    if (url != null) setLocal(() => photoUrl = url);
                  },
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: Text(photoUrl == null ? '添加照片（可选，本地预览上传）' : '更换照片'),
                ),
              ],
            );
          },
        ),
      ],
      onSubmit: () async {
        final parts = <String>[];
        if (checkType == 'snack' && snackCategory != null) {
          parts.add('分类：$snackCategory');
        }
        if (checkType == 'snack' && snackTime != null) {
          parts.add('时间：${snackTime!.format(context)}');
        }
        if (checkType == 'companion' && companionType != null) {
          parts.add('陪伴：$companionType');
        }
        if (checkType == 'companion' && companionMinutes != null) {
          parts.add('时长：$companionMinutes分钟');
        }
        final note = _contentController.text.trim();
        if (note.isNotEmpty) parts.add(note);
        final payload = <String, dynamic>{
          'child_id': childId,
          'check_type': checkType,
          'content': parts.join(' · '),
        };
        if (taskId != null && taskId! > 0) payload['task_id'] = taskId;
        if (photoUrl != null && photoUrl!.isNotEmpty) {
          payload['image_urls'] = [photoUrl];
        }
        final success = await _taskController.createCheckRecord(payload);
        if (success) {
          _contentController.clear();
        }
        return success;
      },
    );
  }
}
