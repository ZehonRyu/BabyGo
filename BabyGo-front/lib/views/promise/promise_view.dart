import 'package:flutter/material.dart';
import 'package:babygo_front/widgets/app_back_button.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/widgets/child_dropdown.dart';
import 'package:babygo_front/widgets/app_text_field.dart';
import 'package:babygo_front/widgets/app_form_sheet.dart';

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
        leading: const AppBackButton(),
        title: Text('亲子承诺书'),
        backgroundColor: AppTokens.primary,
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

    showAppFormSheet(
      context: context,
      title: '新增亲子承诺',
      subtitle: '和孩子约定一件事，完成后一起兑现',
      icon: Icons.handshake_rounded,
      submitText: '发布承诺',
      children: [
        AppTextField(
          controller: titleController,
          label: '承诺标题',
          hint: '例如：每天自己整理书桌',
          prefixIcon: Icons.title_rounded,
          required: true,
          maxLength: 30,
          textInputAction: TextInputAction.next,
        ),
        AppTextField(
          controller: contentController,
          label: '承诺内容',
          hint: '写清楚要做什么、做到什么程度',
          maxLines: 4,
          maxLength: 200,
        ),
        AppTextField(
          controller: rewardController,
          label: '完成奖励',
          hint: '例如：周末一起看电影',
          prefixIcon: Icons.card_giftcard_outlined,
          maxLength: 40,
          helperText: '选填，写下来孩子会更有动力',
        ),
      ],
      onSubmit: () async {
        final title = titleController.text.trim();
        final content = contentController.text.trim();
        if (title.isEmpty || content.isEmpty) {
          Get.snackbar('请填写完整', '标题和内容都不能为空',
              snackPosition: SnackPosition.BOTTOM);
          return false;
        }
        final childId = Safe.asInt(_childController.selectedChild['id'], -1);
        if (childId < 0) {
          Get.snackbar('还没有孩子', '请先在儿童档案里添加宝宝',
              snackPosition: SnackPosition.BOTTOM);
          return false;
        }
        final success = await createPromise({
          'child_id': childId,
          'title': title,
          'content': content,
          'reward_rule': rewardController.text.trim(),
        });
        Get.snackbar(success ? '成功' : '错误', success ? '承诺已发布' : '添加失败',
            snackPosition: SnackPosition.BOTTOM);
        return success;
      },
    );
  }

  Future<void> _deletePromise(int id) async {
    if (id < 0) return;
    final confirm = await showAppConfirm(
      context: context,
      title: '删除这条承诺？',
      message: '删除后孩子端将看不到这条承诺记录。',
      confirmText: '删除',
      danger: true,
    );
    if (confirm == true) {
      final success = await deletePromise(id);
      Get.snackbar(success ? '成功' : '错误', success ? '删除成功' : '删除失败',
          snackPosition: SnackPosition.BOTTOM);
    }
  }
}
