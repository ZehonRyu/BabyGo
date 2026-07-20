import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/controllers/tomato_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/utils/date_util.dart';
import 'package:babygo_front/utils/storage_util.dart';
import 'package:babygo_front/widgets/parent_gate.dart';

class KidHomeView extends StatefulWidget {
  @override
  _KidHomeViewState createState() => _KidHomeViewState();
}

class _KidHomeViewState extends State<KidHomeView> {
  final ChildController _childController = Get.find();
  final UserController _userController = Get.find();
  final TomatoController _tomatoController = Get.find();
  final ApiService _apiService = Get.find();
  
  int todayCheckCount = 0;
  int consecutiveDays = 0;
  Map<String, dynamic>? _todayPlan;

  @override
  void initState() {
    super.initState();
    _loadTodayStats();
  }

  Future<void> _loadTodayStats() async {
    final child = _childController.selectedChild.value.isNotEmpty
        ? _childController.selectedChild.value
        : (_childController.children.isNotEmpty ? _childController.children[0] : null);
    
    if (child != null && child['id'] != null) {
      try {
        final stats = await _apiService.getTodayCheckStats(child['id']);
        final plan = await _apiService.getTodayPlan(child['id']);
        setState(() {
          todayCheckCount = stats['today_count'] ?? 0;
          consecutiveDays = stats['consecutive_days'] ?? 0;
          _todayPlan = plan;
        });
      } catch (e) {
        print('Load today stats error: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _showExitDialog(context);
      },
      child: Scaffold(
      backgroundColor: Color(0xFFfef9e7),
      appBar: AppBar(
        title: Text('小成长星'),
        backgroundColor: Color(0xFFf5a623),
        elevation: 0,
        actions: [
          IconButton(
            tooltip: '家长解锁退出',
            icon: const Icon(Icons.lock_outline),
            onPressed: () => _showExitDialog(context),
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            _buildHeader(),
            _buildScoreBoard(),
            _buildTodayGoal(),
            _buildTomatoStatus(),
            _buildMenu(),
          ],
        ),
      ),
    ),
    );
  }

  Widget _buildTodayGoal() {
    if (_todayPlan == null) return SizedBox.shrink();
    final habit = _todayPlan!['habit'] as Map? ?? {};
    final encouragement = habit['encouragement']?.toString() ?? '';
    final tip = (encouragement.isNotEmpty && !_looksBroken(encouragement))
        ? encouragement
        : '今天也要加油哦！';
    final goal = (_todayPlan!['daily_goal'] ?? 3) as int;
    final progress = (_todayPlan!['goal_progress'] ?? 0) as int;
    final reached = _todayPlan!['goal_reached'] == true;
    final next = _todayPlan!['next_reward'] as Map?;
    final announcement = _todayPlan!['announcement']?.toString() ?? '';

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          if (announcement.isNotEmpty)
            Container(
              width: double.infinity,
              margin: EdgeInsets.only(bottom: 10),
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Color(0xFFFFF3E0),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('📢 $announcement', style: TextStyle(color: Color(0xFFE65100))),
            ),
          Card(
            elevation: 4,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.favorite, color: Color(0xFFf5576c), size: 18),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          tip,
                          style: TextStyle(fontSize: 14, color: Colors.grey[800]),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 14),
                  Text(
                    reached ? '🎉 今日目标已完成！' : '今日目标 $progress / $goal',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: goal == 0 ? 0 : (progress / goal).clamp(0.0, 1.0),
                      minHeight: 10,
                      backgroundColor: Colors.grey[200],
                      valueColor: AlwaysStoppedAnimation(
                        reached ? Color(0xFF43e97b) : Color(0xFFf5a623),
                      ),
                    ),
                  ),
                  if (next != null) ...[
                    SizedBox(height: 14),
                    Text(
                      next['remain'] == 0
                          ? '已够兑换「${next['name']}」啦，去申请吧！'
                          : '再攒 ${next['remain']} 星可兑换「${next['name']}」',
                      style: TextStyle(fontSize: 13, color: Color(0xFF667eea)),
                    ),
                    SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: ((next['progress'] as num?) ?? 0).toDouble().clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: Colors.grey[200],
                        valueColor: AlwaysStoppedAnimation(Color(0xFF4facfe)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(height: 8),
        ],
      ),
    );
  }

  bool _looksBroken(String s) {
    final q = '?'.allMatches(s).length;
    if (q >= 3) return true;
    if (s.contains('\uFFFD')) return true;
    // 纯 ASCII 却带问号，基本是乱码落库
    final onlyAscii = s.codeUnits.every((c) => c < 128);
    return onlyAscii && s.contains('?');
  }

  Widget _buildHeader() {
    return Container(
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFf5a623), Color(0xFFf7b74e)],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(30),
              boxShadow: [
                BoxShadow(color: Colors.black12, blurRadius: 10),
              ],
            ),
            child: Center(
              child: Icon(Icons.child_care, size: 30, color: Color(0xFFf5a623)),
            ),
          ),
          SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Obx(() {
                final child = _childController.selectedChild.value.isNotEmpty
                    ? _childController.selectedChild.value
                    : (_childController.children.isNotEmpty ? _childController.children[0] : {'name': '宝贝'});
                final tipRaw = _todayPlan?['habit']?['encouragement']?.toString();
                final tip = (tipRaw != null && tipRaw.isNotEmpty && !_looksBroken(tipRaw))
                    ? tipRaw
                    : '今天也要加油哦！';
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '你好，${child['name']}!',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    Text(
                      tip,
                      style: TextStyle(fontSize: 14, color: Colors.white70),
                    ),
                  ],
                );
              }),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildScoreBoard() {
    return Padding(
      padding: EdgeInsets.all(16),
      child: Card(
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            children: [
              Text(
                '我的小星星',
                style: TextStyle(fontSize: 16, color: Colors.grey[600]),
              ),
              SizedBox(height: 10),
              Obx(() {
                final child = _childController.selectedChild.value.isNotEmpty
                    ? _childController.selectedChild.value
                    : (_childController.children.isNotEmpty ? _childController.children[0] : {'available_score': 0});
                final score = child['available_score'] ?? 0;
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.star, size: 30, color: Colors.yellow),
                    SizedBox(width: 10),
                    Text(
                      score.toString(),
                      style: TextStyle(fontSize: 48, fontWeight: FontWeight.bold, color: Color(0xFFf5a623)),
                    ),
                  ],
                );
              }),
              SizedBox(height: 10),
              Text(
                '继续努力，兑换更多奖励！',
                style: TextStyle(fontSize: 14, color: Colors.grey[500]),
              ),
              SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _statItem('今日打卡', todayCheckCount.toString(), Icons.check_circle, Color(0xFF667eea)),
                  _statItem('专注时长', '0分钟', Icons.timer, Color(0xFFf5576c)),
                  _statItem('连续天数', '${consecutiveDays}天', Icons.local_fire_department, Color(0xFFff9800)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showExitDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('离开儿童模式'),
          content: const Text('退出需要家长确认，避免孩子误操作。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('继续玩'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await _exitKidMode(fullLogout: false);
              },
              child: const Text('回到角色选择'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await _exitKidMode(fullLogout: true);
              },
              child: const Text('退出登录', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
  }

  Future<void> _exitKidMode({required bool fullLogout}) async {
    final storage = StorageUtil();
    if (storage.getKidExitLockEnabled()) {
      final ok = await ParentGate.challenge(
        title: fullLogout ? '确认退出登录' : '回到家长控制',
        message: fullLogout ? '请输入家长密码以退出账号' : '请输入家长密码以离开儿童模式',
      );
      if (!ok) {
        Get.snackbar('未通过', '需要正确的家长密码', snackPosition: SnackPosition.BOTTOM);
        return;
      }
    }
    if (fullLogout) {
      _userController.logout();
      Get.offAllNamed('/login');
    } else {
      _userController.setRole('');
      storage.saveCurrentChild(null);
      Get.offAllNamed('/role/select');
    }
  }

  Widget _statItem(String label, String value, IconData icon, Color color) {
    return Column(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(child: Icon(icon, size: 20, color: color)),
        ),
        SizedBox(height: 8),
        Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        Text(label, style: TextStyle(fontSize: 12, color: Colors.grey[500])),
      ],
    );
  }

  Widget _buildTomatoStatus() {
    return Obx(() {
      if (_tomatoController.isRunning.value) {
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Card(
            elevation: 4,
            color: Color(0xFFffecd2),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: Color(0xFFf5576c),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        DateUtil.formatTime(_tomatoController.remainingSeconds.value),
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                  ),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('正在专注中...', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        Text('保持专注，不要分心哦！', style: TextStyle(fontSize: 14, color: Colors.grey[600])),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    onPressed: () => _tomatoController.stopTomato(4),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                    child: Text('放弃', style: TextStyle(color: Colors.white)),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return SizedBox.shrink();
    });
  }

  Widget _buildMenu() {
    return Padding(
      padding: EdgeInsets.all(16),
      child: GridView.builder(
        shrinkWrap: true,
        physics: NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 1.1,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: _menuItems.length,
        itemBuilder: (context, index) {
          final item = _menuItems[index];
          return Card(
            elevation: 4,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: InkWell(
              onTap: () => Get.toNamed(item['route']),
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Column(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: item['color'],
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(color: item['color'].withOpacity(0.3), blurRadius: 10),
                        ],
                      ),
                      child: Center(
                        child: Icon(item['icon'], size: 26, color: Colors.white),
                      ),
                    ),
                    SizedBox(height: 12),
                    Text(
                      item['label'],
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.grey[800]),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  final List<Map<String, dynamic>> _menuItems = [
    {'icon': Icons.check_circle, 'label': '日常打卡', 'route': '/kid/check', 'color': Color(0xFF667eea)},
    {'icon': Icons.timer, 'label': '番茄专注', 'route': '/kid/tomato', 'color': Color(0xFFf5576c)},
    {'icon': Icons.card_giftcard, 'label': '兑换奖励', 'route': '/kid/reward', 'color': Color(0xFF4facfe)},
    {'icon': Icons.description, 'label': '亲子承诺', 'route': '/kid/promise', 'color': Color(0xFF43e97b)},
  ];
}