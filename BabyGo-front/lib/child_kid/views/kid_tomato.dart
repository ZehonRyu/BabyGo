import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/tomato_controller.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/controllers/task_controller.dart';
import 'package:babygo_front/utils/date_util.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/config/app_config.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/kid_decor.dart';
import 'package:babygo_front/widgets/app_back_button.dart';

class KidTomatoView extends StatefulWidget {
  @override
  _KidTomatoViewState createState() => _KidTomatoViewState();
}

class _KidTomatoViewState extends State<KidTomatoView> {
  final TomatoController _tomatoController = Get.find();
  final ChildController _childController = Get.find();
  final TaskController _taskController = Get.find();
  int _duration = 25;
  int? _selectedTaskId;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await _taskController.fetchTasks(null);
    if (_taskController.tasks.isNotEmpty) {
      setState(() =>
          _selectedTaskId = Safe.asInt(_taskController.tasks.first['id'], -1));
    }
    final childId = Safe.asInt(
      _childController.selectedChild['id'] ??
          (_childController.children.isNotEmpty
              ? _childController.children.first['id']
              : null),
      -1,
    );
    if (childId >= 0) {
      await _tomatoController.fetchTomatoStatus(childId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final focusing = _tomatoController.isRunning.value;
      return PopScope(
        canPop: !focusing,
        onPopInvoked: (didPop) {
          if (!didPop && focusing) {
            Get.snackbar('专注中', '请完成或放弃后再离开哦',
                snackPosition: SnackPosition.BOTTOM);
          }
        },
        child: Scaffold(
          backgroundColor: AppTokens.kidBg,
          appBar: focusing
              ? null
              : AppBar(
                  leading: const AppBackButton(
                      kidStyle: true, fallback: '/kid/home'),
                  title: const Text(
                    '番茄专注',
                    style: TextStyle(
                        fontWeight: FontWeight.w800, letterSpacing: 1),
                  ),
                  backgroundColor: AppTokens.kidPink,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  centerTitle: true,
                  shape: const RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.vertical(bottom: Radius.circular(24)),
                  ),
                ),
          body: focusing
              ? _buildFocusScreen()
              : KidBackdrop(
                  colors: [AppTokens.kidPink.withOpacity(0.2), AppTokens.kidBg],
                  kidMode: true,
                  child: _buildSetupScreen(),
                ),
        ),
      );
    });
  }

  Widget _buildFocusScreen() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFff9a9e), Color(0xFFfecfef)],
        ),
      ),
      child: SafeArea(
        child: Stack(
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '加油，保持专注！',
                  style: TextStyle(
                      fontSize: 24,
                      color: Colors.white,
                      fontWeight: FontWeight.bold),
                ),
                if (AppConfig.enableDeviceLock)
                  Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('设备已进入专注锁定',
                        style: TextStyle(color: Colors.white70, fontSize: 13)),
                  ),
                SizedBox(height: 40),
                Container(
                  width: 260,
                  height: 260,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.2),
                    border: Border.all(color: Colors.white54, width: 4),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Obx(() => Text(
                              DateUtil.formatTime(
                                  _tomatoController.remainingSeconds.value),
                              style: TextStyle(
                                  fontSize: 52,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white),
                            )),
                        SizedBox(height: 8),
                        Text('剩余时间',
                            style:
                                TextStyle(fontSize: 16, color: Colors.white70)),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: 24),
                Obx(() {
                  final msg = _tomatoController.remoteMessage.value;
                  if (msg.isEmpty) return SizedBox.shrink();
                  return Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24),
                    child: Text(msg,
                        style: TextStyle(color: Colors.white, fontSize: 16),
                        textAlign: TextAlign.center),
                  );
                }),
                SizedBox(height: 30),
                ElevatedButton(
                  onPressed: _showGiveUpDialog,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(horizontal: 40, vertical: 15),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25)),
                  ),
                  child: Text('放弃专注',
                      style: TextStyle(
                          fontSize: 18,
                          color: Color(0xFFf5576c),
                          fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            Positioned(
              top: 6,
              right: 10,
              child: _focusExitButton(),
            ),
          ],
        ),
      ),
    );
  }

  /// 专注全屏时 deliberately 隐藏了 AppBar，这里补一个明确的退出入口，
  /// 避免孩子进入专注后找不到路回去。
  Widget _focusExitButton() {
    return Material(
      color: Colors.white.withOpacity(0.3),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: _showGiveUpDialog,
        child: const SizedBox(
          width: 40,
          height: 40,
          child: Icon(Icons.close_rounded, size: 22, color: Colors.white),
        ),
      ),
    );
  }

  void _showGiveUpDialog() {
    Get.dialog(
      AlertDialog(
        title: Text('确定要放弃吗？'),
        content: Text('放弃后将无法获得星星奖励哦！'),
        actions: [
          TextButton(onPressed: () => Get.back(), child: Text('继续专注')),
          TextButton(
            onPressed: () {
              _tomatoController.stopTomato(4);
              Get.back();
            },
            child: Text('确定放弃', style: TextStyle(color: Colors.red)),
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
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  Text('选择任务（可选）',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  SizedBox(height: 10),
                  Obx(() {
                    final tasks = _taskController.tasks;
                    if (tasks.isEmpty) {
                      return Text('没有任务也可以直接开始自由专注',
                          style: TextStyle(color: Colors.grey));
                    }
                    final ids = tasks
                        .map((t) => Safe.asInt(t['id'], -1))
                        .where((id) => id >= 0)
                        .toList();
                    final value = (_selectedTaskId != null &&
                            ids.contains(_selectedTaskId))
                        ? _selectedTaskId
                        : (ids.isNotEmpty ? ids.first : null);
                    return DropdownButtonFormField<int>(
                      value: value,
                      isExpanded: true,
                      items: tasks
                          .map((t) => DropdownMenuItem(
                                value: Safe.asInt(t['id'], -1),
                                child: Text(Safe.str(t['task_name'], '任务')),
                              ))
                          .toList(),
                      onChanged: (v) => setState(() => _selectedTaskId = v),
                      decoration: InputDecoration(border: OutlineInputBorder()),
                    );
                  }),
                ],
              ),
            ),
          ),
          SizedBox(height: 16),
          Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  Text('专注时长 $_duration 分钟',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  Slider(
                    value: _duration.toDouble(),
                    min: 5,
                    max: 60,
                    divisions: 11,
                    activeColor: Color(0xFFf5576c),
                    onChanged: (v) => setState(() => _duration = v.toInt()),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 24),
          ElevatedButton(
            onPressed: _start,
            style: ElevatedButton.styleFrom(
              minimumSize: Size(double.infinity, 50),
              backgroundColor: Color(0xFFf5576c),
            ),
            child: Text('开始专注',
                style: TextStyle(
                    fontSize: 18,
                    color: Colors.white,
                    fontWeight: FontWeight.bold)),
          ),
          SizedBox(height: 12),
          Text(
            AppConfig.enableDeviceLock
                ? '开始后会请求「屏幕固定」，请点允许，这样就不会被其它 App 打扰'
                : '专注期间请认真完成哦',
            style: TextStyle(fontSize: 13, color: Colors.grey[600]),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Future<void> _start() async {
    final childId = Safe.asInt(
      _childController.selectedChild['id'] ??
          (_childController.children.isNotEmpty
              ? _childController.children.first['id']
              : null),
      -1,
    );
    if (childId < 0) {
      Get.snackbar('提示', '请先选择儿童身份', snackPosition: SnackPosition.BOTTOM);
      return;
    }
    final taskId = (_selectedTaskId != null && _selectedTaskId! > 0)
        ? _selectedTaskId
        : null;
    final ok = await _tomatoController.startTomato(
        childId, taskId, _duration, 'android');
    if (!ok) {
      Get.snackbar('提示', '启动失败，可能已有进行中的专注',
          snackPosition: SnackPosition.BOTTOM);
    }
  }
}
