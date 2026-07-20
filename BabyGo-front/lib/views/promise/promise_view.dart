import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/widgets/child_dropdown.dart';

class PromiseView extends StatefulWidget {
  @override
  _PromiseViewState createState() => _PromiseViewState();
}

class _PromiseViewState extends State<PromiseView> {
  final ChildController _childController = Get.find();
  final ApiService _apiService = Get.find();
  final RxList<dynamic> promises = [].obs;
  final RxBool isLoading = false.obs;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (_childController.children.isEmpty) {
      await _childController.fetchChildren();
    }
    await fetchPromises();
  }

  Future<void> fetchPromises() async {
    isLoading.value = true;
    try {
      final childId = Safe.asInt(_childController.selectedChild['id'], -1);
      if (childId < 0) {
        promises.clear();
        return;
      }
      promises.assignAll(await _apiService.getPromises(childId));
    } catch (e) {
      print('Fetch promises error: $e');
      promises.clear();
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> createPromise(Map<String, dynamic> data) async {
    try {
      await _apiService.createPromise(data);
      await fetchPromises();
      return true;
    } catch (e) {
      print('Create promise error: $e');
      return false;
    }
  }

  Future<bool> deletePromise(int id) async {
    try {
      await _apiService.deletePromise(id);
      await fetchPromises();
      return true;
    } catch (e) {
      print('Delete promise error: $e');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('亲子承诺书'),
        backgroundColor: Color(0xFF43e97b),
        actions: [
          IconButton(icon: Icon(Icons.add), onPressed: _showAddDialog),
        ],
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
                      onChanged: (_) => fetchPromises(),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 20),
            Obx(() {
              if (isLoading.value) return Center(child: CircularProgressIndicator());
              if (promises.isEmpty) {
                return Center(
                  child: Column(
                    children: [
                      Icon(Icons.description, size: 48, color: Colors.grey[300]),
                      SizedBox(height: 16),
                      Text('暂无承诺书', style: TextStyle(color: Colors.grey[500])),
                      TextButton(onPressed: _showAddDialog, child: Text('添加承诺书')),
                    ],
                  ),
                );
              }
              return ListView.builder(
                shrinkWrap: true,
                physics: NeverScrollableScrollPhysics(),
                itemCount: promises.length,
                itemBuilder: (context, index) => _promiseCard(Safe.mapOf(promises[index])),
              );
            }),
            SizedBox(height: 20),
            Text(
              '温馨提示：和孩子一起制定承诺书，培养良好习惯',
              style: TextStyle(color: Colors.grey[500], fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _promiseCard(Map<String, dynamic> promise) {
    final reward = Safe.str(promise['reward_rule'] ?? promise['reward']);
    final accepted = Safe.asBool(promise['kid_accepted']);
    return Card(
      elevation: 3,
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: Color(0xFF43e97b).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(child: Icon(Icons.check_circle, color: Color(0xFF43e97b))),
            ),
            SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(Safe.str(promise['title'], '未命名承诺'),
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  SizedBox(height: 4),
                  Text(Safe.str(promise['content']), style: TextStyle(fontSize: 14, color: Colors.grey[600])),
                  if (reward.isNotEmpty) ...[
                    SizedBox(height: 4),
                    Text('奖励: $reward', style: TextStyle(fontSize: 12, color: Colors.green)),
                  ],
                  SizedBox(height: 4),
                  Text(
                    accepted ? '孩子已确认' : '等待孩子确认',
                    style: TextStyle(fontSize: 12, color: accepted ? Colors.green : Colors.orange),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: Icon(Icons.delete, color: Colors.red),
              onPressed: () => _deletePromise(Safe.asInt(promise['id'], -1)),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddDialog() {
    final titleController = TextEditingController();
    final contentController = TextEditingController();
    final rewardController = TextEditingController();

    Get.dialog(
      AlertDialog(
        title: Text('添加承诺书'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: titleController, decoration: InputDecoration(labelText: '承诺标题')),
            TextField(controller: contentController, decoration: InputDecoration(labelText: '承诺内容'), maxLines: 3),
            TextField(controller: rewardController, decoration: InputDecoration(labelText: '完成奖励（可选）')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: Text('取消')),
          TextButton(
            onPressed: () async {
              final title = titleController.text.trim();
              final content = contentController.text.trim();
              if (title.isEmpty || content.isEmpty) {
                Get.snackbar('提示', '请填写完整信息', snackPosition: SnackPosition.BOTTOM);
                return;
              }
              final childId = Safe.asInt(_childController.selectedChild['id'], -1);
              if (childId < 0) {
                Get.snackbar('提示', '请先添加儿童', snackPosition: SnackPosition.BOTTOM);
                return;
              }
              final success = await createPromise({
                'child_id': childId,
                'title': title,
                'content': content,
                'reward_rule': rewardController.text.trim(),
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

  Future<void> _deletePromise(int id) async {
    if (id < 0) return;
    final confirm = await Get.dialog<bool>(
      AlertDialog(
        title: Text('确认删除'),
        content: Text('确定要删除这个承诺书吗？'),
        actions: [
          TextButton(onPressed: () => Get.back(result: false), child: Text('取消')),
          TextButton(onPressed: () => Get.back(result: true), child: Text('确定')),
        ],
      ),
    );
    if (confirm == true) {
      final success = await deletePromise(id);
      Get.snackbar(success ? '成功' : '错误', success ? '删除成功' : '删除失败', snackPosition: SnackPosition.BOTTOM);
    }
  }
}
