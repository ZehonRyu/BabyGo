import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/task_controller.dart';

class CheckRewardConfigView extends StatefulWidget {
  @override
  _CheckRewardConfigViewState createState() => _CheckRewardConfigViewState();
}

class _CheckRewardConfigViewState extends State<CheckRewardConfigView> {
  final TaskController _taskController = Get.find();

  static const _typeMeta = {
    'homework': {'label': '作业专注', 'icon': Icons.book, 'color': Color(0xFF667eea)},
    'snack': {'label': '零食记录', 'icon': Icons.fastfood, 'color': Color(0xFFf5576c)},
    'mood': {'label': '情绪日记', 'icon': Icons.sentiment_satisfied, 'color': Color(0xFF4facfe)},
    'companion': {'label': '亲子陪伴', 'icon': Icons.family_restroom, 'color': Color(0xFF43e97b)},
  };

  @override
  void initState() {
    super.initState();
    _taskController.fetchCheckRewardConfigs();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('打卡奖励配置'),
        backgroundColor: Color(0xFF667eea),
      ),
      body: Obx(() {
        final configs = _taskController.checkRewardConfigs;
        if (configs.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('加载配置中...', style: TextStyle(color: Colors.grey)),
              ],
            ),
          );
        }
        return ListView.builder(
          padding: EdgeInsets.all(16),
          itemCount: configs.length,
          itemBuilder: (context, index) {
            final config = configs[index];
            final type = config['check_type']?.toString() ?? '';
            final meta = _typeMeta[type] ?? {
              'label': type,
              'icon': Icons.star,
              'color': Colors.grey,
            };
            final score = (config['reward_score'] ?? 0).toDouble();
            return Card(
              margin: EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              child: ListTile(
                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                leading: CircleAvatar(
                  backgroundColor: meta['color'] as Color,
                  child: Icon(meta['icon'] as IconData, color: Colors.white),
                ),
                title: Text(meta['label'] as String, style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('每次打卡奖励星星数'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '+${score.toStringAsFixed(score.truncateToDouble() == score ? 0 : 1)}',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFf5a623),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.edit, color: Color(0xFF667eea)),
                      onPressed: () => _editScore(config),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      }),
    );
  }

  void _editScore(Map config) {
    final controller = TextEditingController(
      text: '${config['reward_score'] ?? 0}',
    );
    Get.dialog(
      AlertDialog(
        title: Text('修改奖励星星'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: '星星数量',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: Text('取消')),
          TextButton(
            onPressed: () async {
              final value = double.tryParse(controller.text.trim());
              if (value == null || value < 0) {
                Get.snackbar('提示', '请输入有效的非负数字', snackPosition: SnackPosition.BOTTOM);
                return;
              }
              Get.back();
              final id = (config['id'] is num)
                  ? (config['id'] as num).toInt()
                  : int.tryParse('${config['id']}') ?? -1;
              if (id < 0) {
                Get.snackbar('错误', '配置无效', snackPosition: SnackPosition.BOTTOM);
                return;
              }
              final ok = await _taskController.updateCheckRewardConfig(id, value);
              if (ok) {
                Get.snackbar('成功', '奖励配置已更新', snackPosition: SnackPosition.BOTTOM);
              } else {
                Get.snackbar('错误', '更新失败', snackPosition: SnackPosition.BOTTOM);
              }
            },
            child: Text('保存'),
          ),
        ],
      ),
    );
  }
}
