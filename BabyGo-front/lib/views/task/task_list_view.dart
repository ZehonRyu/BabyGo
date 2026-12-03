import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/task_controller.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/widgets/app_text_field.dart';
import 'package:babygo_front/widgets/app_form_sheet.dart';
import 'package:babygo_front/widgets/app_back_button.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:flutter/services.dart';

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
        backgroundColor: AppTokens.primary,
        leading: const AppBackButton(fallback: '/tomato'),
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
    final confirm = await showAppConfirm(
      context: context,
      title: '删除这个任务？',
      message: '删除后孩子端将不再显示这个打卡任务，历史打卡记录会保留。',
      confirmText: '删除',
      danger: true,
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

    showAppFormSheet(
      context: context,
      title: '新建打卡任务',
      subtitle: '孩子完成后会自动获得星星',
      icon: Icons.checklist_rounded,
      submitText: '创建任务',
      children: [
        AppTextField(
          controller: nameController,
          label: '任务名称',
          hint: '例如：自己刷牙',
          prefixIcon: Icons.task_alt_rounded,
          required: true,
          maxLength: 30,
          textInputAction: TextInputAction.next,
        ),
        AppTextField(
          controller: descController,
          label: '任务描述',
          hint: '补充说明，帮孩子理解要做什么',
          maxLines: 3,
          maxLength: 100,
        ),
        AppTextField(
          controller: scoreController,
          label: '奖励积分',
          hint: '例如：5',
          prefixIcon: Icons.star_outline_rounded,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          maxLength: 3,
          textInputAction: TextInputAction.done,
          helperText: '完成一次获得的星星数量',
        ),
        StatefulBuilder(
          builder: (ctx, setLocal) {
            const options = [
              {'key': 'daily', 'label': '每天'},
              {'key': 'weekday', 'label': '工作日'},
              {'key': 'weekend', 'label': '周末'},
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '频率',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: options.map((o) {
                    final selected = selectedFrequency == o['key'];
                    final isLast = o == options.last;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: isLast ? 0 : 10),
                        child: GestureDetector(
                          onTap: () {
                            selectedFrequency = o['key']!;
                            setLocal(() {});
                          },
                          child: AnimatedContainer(
                            duration: AppTokens.durationFast,
                            height: 50,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppTokens.primary.withOpacity(0.1)
                                  : const Color(0xFFF7F8FC),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected
                                    ? AppTokens.primary
                                    : const Color(0xFFE2E5EF),
                                width: selected ? 1.8 : 1.2,
                              ),
                            ),
                            child: Text(
                              o['label']!,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected
                                    ? AppTokens.primary
                                    : AppTokens.textSecondary,
                              ),
                            ),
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
      ],
      onSubmit: () async {
        final name = nameController.text.trim();
        final score = int.tryParse(scoreController.text.trim()) ?? 0;
        if (name.isEmpty) {
          Get.snackbar('请填写名称', '任务名称不能为空',
              snackPosition: SnackPosition.BOTTOM);
          return false;
        }
        final success = await _taskController.createTask({
          'task_name': name,
          'description': descController.text.trim(),
          'reward_score': score,
          'cycle_type': selectedFrequency,
          'task_type': 'check',
        });
        Get.snackbar(success ? '成功' : '错误', success ? '任务已创建' : '添加失败',
            snackPosition: SnackPosition.BOTTOM);
        return success;
      },
    );
  }
}
