import 'package:flutter/material.dart';
import 'package:babygo_front/widgets/app_back_button.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/task_controller.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/utils/date_util.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/widgets/child_dropdown.dart';
import 'package:babygo_front/theme/app_theme.dart';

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

  void _createCheckRecord(String checkType) {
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

    Get.dialog(
      AlertDialog(
        title: Text(_getCheckTypeName(checkType)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (rewardScore > 0)
              Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  '完成可获得 $rewardScore 颗星星',
                  style: TextStyle(color: Color(0xFFf5a623), fontWeight: FontWeight.bold),
                ),
              ),
            TextField(
              controller: _contentController,
              decoration: InputDecoration(labelText: '备注（可选）', hintText: '今天完成了什么？'),
              maxLines: 3,
              textInputAction: TextInputAction.done,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: Text('取消')),
          TextButton(
            onPressed: () async {
              final success = await _taskController.createCheckRecord({
                'child_id': childId,
                'check_type': checkType,
                'content': _contentController.text.trim(),
              });
              if (success) {
                Get.back();
                _contentController.clear();
              }
            },
            child: Text('确定'),
          ),
        ],
      ),
    );
  }
}
