import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/views/child/habit_setting_view.dart';
import 'package:babygo_front/utils/safe.dart';

class ChildListView extends StatelessWidget {
  final ChildController _childController = Get.find();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('儿童档案'),
        backgroundColor: Color(0xFF667eea),
        actions: [
          IconButton(
            icon: Icon(Icons.add),
            onPressed: () => _showAddDialog(),
          ),
        ],
      ),
      body: Obx(() {
        if (_childController.isLoading.value) {
          return Center(child: CircularProgressIndicator());
        }
        if (_childController.children.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.child_care, size: 48, color: Colors.grey[300]),
                SizedBox(height: 16),
                Text('还没有添加儿童', style: TextStyle(color: Colors.grey[500])),
                TextButton(
                  onPressed: () => _showAddDialog(),
                  child: Text('添加儿童'),
                ),
              ],
            ),
          );
        }
        return ListView.builder(
          itemCount: _childController.children.length,
          itemBuilder: (context, index) {
            final child = Safe.mapOf(_childController.children[index]);
            final ageText = Safe.ageLabel(child['age']);
            return Card(
              margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: ListTile(
                leading: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: Color(0xFFf093fb),
                    borderRadius: BorderRadius.circular(25),
                  ),
                  child: Center(
                    child: Text(
                      Safe.initial(child),
                      style: TextStyle(fontSize: 20, color: Colors.white),
                    ),
                  ),
                ),
                title: Text(Safe.name(child), style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                  '$ageText${_genderText(child['gender'])} · 可用积分: ${Safe.asDouble(child['available_score'])}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: '习惯设置',
                      icon: Icon(Icons.tune, color: Color(0xFF667eea)),
                      onPressed: () => Get.to(() => HabitSettingView(child: child)),
                    ),
                    IconButton(
                      icon: Icon(Icons.edit, color: Colors.grey[500]),
                      onPressed: () => _showEditDialog(child),
                    ),
                    IconButton(
                      icon: Icon(Icons.delete, color: Colors.red),
                      onPressed: () => _deleteChild(Safe.asInt(child['id'], -1)),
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

  String _genderText(dynamic g) {
    if (g == 'male') return ' · 男孩';
    if (g == 'female') return ' · 女孩';
    if (g == 'other') return ' · 宝贝';
    return '';
  }

  void _showAddDialog() {
    final TextEditingController nameController = TextEditingController();
    final TextEditingController ageController = TextEditingController();
    String gender = 'other';

    Get.dialog(
      AlertDialog(
        title: Text('添加儿童'),
        content: StatefulBuilder(
          builder: (context, setLocal) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: InputDecoration(labelText: '姓名'),
                ),
                TextField(
                  controller: ageController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: '年龄'),
                ),
                SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: gender,
                  decoration: InputDecoration(labelText: '性别'),
                  items: [
                    DropdownMenuItem(value: 'male', child: Text('男孩')),
                    DropdownMenuItem(value: 'female', child: Text('女孩')),
                    DropdownMenuItem(value: 'other', child: Text('保密/其他')),
                  ],
                  onChanged: (v) => setLocal(() => gender = v ?? 'other'),
                ),
              ],
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: Text('取消'),
          ),
          TextButton(
            onPressed: () async {
              final name = nameController.text.trim();
              final age = int.tryParse(ageController.text.trim()) ?? 0;

              if (name.isEmpty) {
                Get.snackbar('提示', '请输入姓名', snackPosition: SnackPosition.BOTTOM);
                return;
              }

              final success = await _childController.createChild({
                'name': name,
                'age': age,
                'gender': gender,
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

  void _showEditDialog(Map<String, dynamic> child) {
    final TextEditingController nameController = TextEditingController(text: Safe.name(child, ''));
    final TextEditingController ageController = TextEditingController(
      text: child['age'] == null ? '' : Safe.asInt(child['age']).toString(),
    );
    String gender = (child['gender'] ?? 'other').toString();
    if (!['male', 'female', 'other'].contains(gender)) gender = 'other';

    Get.dialog(
      AlertDialog(
        title: Text('编辑儿童'),
        content: StatefulBuilder(
          builder: (context, setLocal) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: InputDecoration(labelText: '姓名'),
                ),
                TextField(
                  controller: ageController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: '年龄'),
                ),
                SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: gender,
                  decoration: InputDecoration(labelText: '性别'),
                  items: [
                    DropdownMenuItem(value: 'male', child: Text('男孩')),
                    DropdownMenuItem(value: 'female', child: Text('女孩')),
                    DropdownMenuItem(value: 'other', child: Text('保密/其他')),
                  ],
                  onChanged: (v) => setLocal(() => gender = v ?? 'other'),
                ),
              ],
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: Text('取消'),
          ),
          TextButton(
            onPressed: () async {
              final name = nameController.text.trim();
              final age = int.tryParse(ageController.text.trim()) ?? 0;

              if (name.isEmpty) {
                Get.snackbar('提示', '请输入姓名', snackPosition: SnackPosition.BOTTOM);
                return;
              }

              final success = await _childController.updateChild(child['id'], {
                'name': name,
                'age': age,
                'gender': gender,
              });

              if (success) {
                Get.back();
                Get.snackbar('成功', '修改成功', snackPosition: SnackPosition.BOTTOM);
              } else {
                Get.snackbar('错误', '修改失败', snackPosition: SnackPosition.BOTTOM);
              }
            },
            child: Text('确定'),
          ),
        ],
      ),
    );
  }

  void _deleteChild(int id) async {
    if (id < 0) return;
    final confirm = await Get.dialog(
      AlertDialog(
        title: Text('确认删除'),
        content: Text('确定要删除这个儿童档案吗？'),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: Text('取消'),
          ),
          TextButton(
            onPressed: () => Get.back(result: true),
            child: Text('确定'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final success = await _childController.deleteChild(id);
      if (success) {
        Get.snackbar('成功', '删除成功', snackPosition: SnackPosition.BOTTOM);
      } else {
        Get.snackbar('错误', '删除失败', snackPosition: SnackPosition.BOTTOM);
      }
    }
  }
}
