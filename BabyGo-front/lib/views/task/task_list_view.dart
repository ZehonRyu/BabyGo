import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/task_controller.dart';
import 'package:babygo_front/utils/safe.dart';

class TaskListView extends StatefulWidget {
  @override
  _TaskListViewState createState() => _TaskListViewState();
}

class _TaskListViewState extends State<TaskListView> {
  final TaskController _taskController = Get.find();

  @override
  void initState() {
    super.initState();
    _taskController.fetchTasks(null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('任务管理'),
        backgroundColor: Color(0xFF667eea),
        leading: IconButton(
          icon: Icon(Icons.arrow_back),
          onPressed: () {
            if (Get.previousRoute.isNotEmpty) {
              Get.back();
            } else {
              Get.offAllNamed('/home');
            }
          },
        ),
        actions: [
          IconButton(icon: Icon(Icons.add), onPressed: _showAddDialog),
        ],
      ),
      body: Obx(() {
        if (_taskController.isLoading.value) {
          return Center(child: CircularProgressIndicator());
        }
        if (_taskController.tasks.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.task, size: 48, color: Colors.grey[300]),
                SizedBox(height: 16),
                Text('还没有任务', style: TextStyle(color: Colors.grey[500])),
                TextButton(onPressed: _showAddDialog, child: Text('添加任务')),
              ],
            ),
          );
        }
        return ListView.builder(
          itemCount: _taskController.tasks.length,
          itemBuilder: (context, index) {
            final task = Safe.mapOf(_taskController.tasks[index]);
            return Card(
              margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            Safe.str(task['task_name'], '未命名任务'),
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                        ),
                        Text(
                          '+${Safe.asDouble(task['reward_score'])}积分',
                          style: TextStyle(fontSize: 16, color: Colors.green),
                        ),
                      ],
                    ),
                    SizedBox(height: 8),
                    Text(
                      Safe.str(task['description'], '暂无描述'),
                      style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                    ),
                    SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          '频率: ${_getFrequencyName(Safe.str(task['cycle_type']))}',
                          style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                        ),
                        Spacer(),
                        IconButton(
                          icon: Icon(Icons.delete, color: Colors.red),
                          onPressed: () => _deleteTask(Safe.asInt(task['id'], -1)),
                        ),
                      ],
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

  String _getFrequencyName(String type) {
    switch (type) {
      case 'daily':
        return '每天';
      case 'weekday':
        return '工作日';
      case 'weekend':
        return '周末';
      default:
        return type.isEmpty ? '不限' : type;
    }
  }

  Future<void> _deleteTask(int id) async {
    if (id < 0) return;
    final confirm = await Get.dialog<bool>(
      AlertDialog(
        title: Text('确认删除'),
        content: Text('确定要删除这个任务吗？'),
        actions: [
          TextButton(onPressed: () => Get.back(result: false), child: Text('取消')),
          TextButton(onPressed: () => Get.back(result: true), child: Text('确定')),
        ],
      ),
    );
    if (confirm == true) {
      final success = await _taskController.deleteTask(id);
      Get.snackbar(success ? '成功' : '错误', success ? '删除成功' : '删除失败',
          snackPosition: SnackPosition.BOTTOM);
    }
  }

  void _showAddDialog() {
    final nameController = TextEditingController();
    final descController = TextEditingController();
    final scoreController = TextEditingController();
    String selectedFrequency = 'daily';

    Get.dialog(
      AlertDialog(
        title: Text('添加任务'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: InputDecoration(labelText: '任务名称')),
            TextField(
                controller: descController, decoration: InputDecoration(labelText: '任务描述'), maxLines: 2),
            TextField(
              controller: scoreController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: '奖励积分'),
            ),
            SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: selectedFrequency,
              decoration: InputDecoration(labelText: '频率'),
              items: [
                DropdownMenuItem(value: 'daily', child: Text('每天')),
                DropdownMenuItem(value: 'weekday', child: Text('工作日')),
                DropdownMenuItem(value: 'weekend', child: Text('周末')),
              ],
              onChanged: (value) {
                if (value != null) selectedFrequency = value;
              },
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: Text('取消')),
          TextButton(
            onPressed: () async {
              final name = nameController.text.trim();
              final score = int.tryParse(scoreController.text.trim()) ?? 0;
              if (name.isEmpty) {
                Get.snackbar('提示', '请输入任务名称', snackPosition: SnackPosition.BOTTOM);
                return;
              }
              final success = await _taskController.createTask({
                'task_name': name,
                'description': descController.text.trim(),
                'reward_score': score,
                'cycle_type': selectedFrequency,
                'task_type': 'check',
              });
              if (success) {
                Get.back();
                Get.snackbar('成功', '添加成功', snackPosition: SnackPosition.BOTTOM);
              } else {
                Get.snackbar('错误', '添加失败', snackPosition: SnackPosition.BOTTOM);
              }
            },
            child: Text('确定'),
          ),
        ],
      ),
    );
  }
}
