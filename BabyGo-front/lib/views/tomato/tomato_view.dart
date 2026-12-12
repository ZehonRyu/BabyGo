import 'package:flutter/material.dart';
import 'package:babygo_front/widgets/app_back_button.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/tomato_controller.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/controllers/task_controller.dart';
import 'package:babygo_front/utils/date_util.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/widgets/child_dropdown.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/app_form_sheet.dart';

class TomatoView extends StatefulWidget {
  @override
  _TomatoViewState createState() => _TomatoViewState();
}

class _TomatoViewState extends State<TomatoView> {
  final TomatoController _tomatoController = Get.find();
  final ChildController _childController = Get.find();
  final TaskController _taskController = Get.find();
  int _duration = 25;
  int? _selectedTaskId;
  /// 默认给自己专注；切到孩子才用儿童档案。
  bool _forSelf = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _tomatoController.subject = const {'subject_type': 'user'};
    if (_childController.children.isEmpty) {
      await _childController.fetchChildren();
    }
    await _taskController.fetchTasks(null);
    if (_taskController.tasks.isNotEmpty) {
      setState(() => _selectedTaskId = Safe.asInt(_taskController.tasks.first['id'], -1));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('番茄专注'),
        backgroundColor: Color(0xFFf5576c),
      ),
      body: Obx(() {
        if (_tomatoController.isRunning.value) {
          return _buildFocusScreen();
        }
        return _buildSetupScreen();
      }),
    );
  }

  Widget _buildFocusScreen() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppTokens.primary, AppTokens.primaryDark],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('专注中', style: TextStyle(fontSize: 24, color: Colors.white70)),
          SizedBox(height: 40),
          Container(
            width: 280,
            height: 280,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white10,
              border: Border.all(color: Colors.white30, width: 4),
            ),
            child: Center(
              child: Obx(() => Text(
                    DateUtil.formatTime(_tomatoController.remainingSeconds.value),
                    style: TextStyle(fontSize: 56, fontWeight: FontWeight.bold, color: Colors.white),
                  )),
            ),
          ),
          SizedBox(height: 40),
          Text('保持专注，不要分心哦！', style: TextStyle(fontSize: 18, color: Colors.white)),
          SizedBox(height: 60),
          ElevatedButton(
            onPressed: () async {
              final ok = await showAppConfirm(
                context: context,
                title: '要放弃这次专注吗？',
                message: '放弃后本次专注不计入奖励，需要重新开始计时。',
                confirmText: '放弃专注',
                danger: true,
              );
              if (ok == true) {
                await _tomatoController.stopTomato(4);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              padding: EdgeInsets.symmetric(horizontal: 40, vertical: 15),
            ),
            child: Text('放弃专注', style: TextStyle(fontSize: 18, color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildSetupScreen() {
    return SingleChildScrollView(
      padding: EdgeInsets.all(16),
      child: Column(
        children: [
          Card(
            elevation: 4,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  Text('这次为谁专注', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text('我自己'),
                        selected: _forSelf,
                        onSelected: (_) {
                          setState(() => _forSelf = true);
                          _tomatoController.subject = const {'subject_type': 'user'};
                        },
                      ),
                      ChoiceChip(
                        label: Text('孩子'),
                        selected: !_forSelf,
                        onSelected: (_) {
                          setState(() => _forSelf = false);
                          _tomatoController.subject = null;
                        },
                      ),
                    ],
                  ),
                  if (!_forSelf) ...[
                    SizedBox(height: 10),
                    ChildDropdown(controller: _childController),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(height: 16),
          Card(
            elevation: 4,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('选择任务', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                      // 建任务已经不在这里了：能力都在「定目标」那边，
                      // 这里只留一个入口，避免两条路各建一套、重复催同一个人
                      TextButton(
                        onPressed: () => Get.toNamed('/coach/diy'),
                        child: const Text('定目标'),
                      ),
                    ],
                  ),
                  SizedBox(height: 10),
                  Obx(() {
                    final tasks = _taskController.tasks;
                    if (tasks.isEmpty) {
                      return Text(
                        '还没有目标。去「教练」说一句，它会给你一件今天能做完的事；也可以直接开始自由专注。',
                        style: TextStyle(color: Colors.grey[600], height: 1.5),
                      );
                    }
                    final ids = tasks.map((t) => Safe.asInt(t['id'], -1)).where((id) => id >= 0).toList();
                    final value = (_selectedTaskId != null && ids.contains(_selectedTaskId))
                        ? _selectedTaskId
                        : (ids.isNotEmpty ? ids.first : null);
                    return DropdownButtonFormField<int>(
                      value: value,
                      isExpanded: true,
                      items: tasks.map((task) {
                        return DropdownMenuItem<int>(
                          value: Safe.asInt(task['id'], -1),
                          child: Text(Safe.str(task['task_name'], '未命名任务')),
                        );
                      }).toList(),
                      onChanged: (id) => setState(() => _selectedTaskId = id),
                      decoration: InputDecoration(border: OutlineInputBorder()),
                    );
                  }),
                ],
              ),
            ),
          ),
          SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => Get.toNamed('/check'),
              icon: const Icon(Icons.photo_camera_outlined, size: 16),
              label: const Text('证明不了的事，去拍照打卡',
                  style: TextStyle(fontSize: 12)),
            ),
          ),
          SizedBox(height: 4),
          Card(
            elevation: 4,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  Text('专注时长（分钟）', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Slider(
                          value: _duration.toDouble(),
                          min: 5,
                          max: 120,
                          divisions: 23,
                          onChanged: (value) => setState(() => _duration = value.toInt()),
                          activeColor: Color(0xFFf5576c),
                        ),
                      ),
                      SizedBox(width: 10),
                      Text('$_duration分钟'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 30),
          ElevatedButton(
            onPressed: _startFocus,
            style: ElevatedButton.styleFrom(
              minimumSize: Size(double.infinity, 50),
              backgroundColor: Color(0xFFf5576c),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text('开始专注', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
          ),
          SizedBox(height: 20),
          Text(_forSelf ? '这段专注会记进你的专注记录' : '专注完成后将获得相应积分奖励',
              style: TextStyle(color: Colors.grey[500])),
          if (!_forSelf) ...[
          SizedBox(height: 40),
          Card(
            elevation: 4,
            color: Colors.orange[50],
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(Icons.phone_android, color: Colors.orange),
                      SizedBox(width: 10),
                      Text('远程管控', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  SizedBox(height: 16),
                  Text(
                    '当孩子正在进行番茄专注时，您可以通过此功能远程终止。孩子端会在几秒内自动解锁屏幕。',
                    style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                  ),
                  SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _showRemoteControl,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange,
                      minimumSize: Size(double.infinity, 40),
                    ),
                    child: Text('查看孩子状态', style: TextStyle(color: Colors.white)),
                  ),
                ],
              ),
            ),
          ),
          ],
        ],
      ),
    );
  }

  Future<void> _startFocus() async {
    final childId = Safe.asInt(_childController.selectedChild['id'], -1);
    if (!_forSelf && childId < 0) {
      Get.snackbar('提示', '请先选择孩子', snackPosition: SnackPosition.BOTTOM);
      return;
    }
    final taskId = (_selectedTaskId != null && _selectedTaskId! > 0) ? _selectedTaskId : null;
    final success = await _tomatoController.startTomato(childId, taskId, _duration, 'android');
    if (!success) {
      Get.snackbar('错误', '启动失败，请重试', snackPosition: SnackPosition.BOTTOM);
    }
  }

  void _showRemoteControl() {
    final childId = Safe.asInt(_childController.selectedChild['id'], -1);
    final childName = Safe.name(_childController.selectedChild);
    if (childId < 0) {
      Get.snackbar('提示', '请先添加儿童', snackPosition: SnackPosition.BOTTOM);
      return;
    }

    Get.dialog(
      AlertDialog(
        title: Text('远程管控 - $childName'),
        content: SizedBox(
          width: 300,
          child: Obx(() {
            final hasTomato = _tomatoController.isRunning.value &&
                _tomatoController.currentTomatoId >= 0;
            if (!hasTomato) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.pause_circle_filled, size: 48, color: Colors.grey[300]),
                  SizedBox(height: 16),
                  Text('孩子当前没有进行专注任务'),
                ],
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('孩子正在专注中', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                SizedBox(height: 20),
                Text(
                  DateUtil.formatTime(_tomatoController.remainingSeconds.value),
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFFf5576c)),
                ),
                SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => _confirmRemoteStop(childName),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red, minimumSize: Size(double.infinity, 40)),
                  child: Text('远程终止专注', style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          }),
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: Text('关闭')),
        ],
      ),
    );

    _tomatoController.fetchTomatoStatus(childId);
  }

  void _confirmRemoteStop(String childName) {
    Get.dialog(
      AlertDialog(
        title: Text('确认远程终止'),
        content: Text('确定要强制终止 $childName 的专注任务吗？'),
        actions: [
          TextButton(onPressed: () => Get.back(), child: Text('取消')),
          TextButton(
            onPressed: () async {
              final tomatoId = _tomatoController.currentTomatoId;
              if (tomatoId < 0) {
                Get.snackbar('提示', '未找到进行中的专注', snackPosition: SnackPosition.BOTTOM);
                return;
              }
              final success = await _tomatoController.remoteStopTomato(tomatoId);
              if (success) {
                Get.back();
                Get.back();
                Get.snackbar('成功', '已远程终止专注任务', snackPosition: SnackPosition.BOTTOM);
              } else {
                Get.snackbar('错误', '操作失败', snackPosition: SnackPosition.BOTTOM);
              }
            },
            child: Text('确定'),
          ),
        ],
      ),
    );
  }
}
