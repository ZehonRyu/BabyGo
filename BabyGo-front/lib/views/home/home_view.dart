import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/controllers/tomato_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/utils/date_util.dart';
import 'package:babygo_front/utils/safe.dart';

class HomeView extends StatefulWidget {
  @override
  _HomeViewState createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  final UserController _userController = Get.find();
  final ChildController _childController = Get.find();
  final TomatoController _tomatoController = Get.find();
  final ApiService _api = Get.find();
  Map<String, dynamic> _summary = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    if (_childController.children.isEmpty) {
      await _childController.fetchChildren();
    }
    try {
      final s = await _api.getHomeSummary();
      if (mounted) setState(() => _summary = s);
    } catch (_) {}
  }

  String _genderLabel(dynamic g) {
    if (g == 'male') return '男孩';
    if (g == 'female') return '女孩';
    if (g == 'other') return '宝贝';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final announcement = Safe.str(_summary['announcement']);
    final pendingReviews = Safe.asInt(_summary['pending_reviews']);
    final pendingExchanges = Safe.asInt(_summary['pending_exchanges']);
    final unaccepted = Safe.asInt(_summary['unaccepted_promises']);
    final todayChecks = Safe.asInt(_summary['today_checks']);

    return Scaffold(
      appBar: AppBar(
        title: Text('小成长星'),
        backgroundColor: Color(0xFF667eea),
        actions: [
          IconButton(
            icon: Icon(Icons.person),
            onPressed: () => Get.toNamed('/profile'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: SingleChildScrollView(
          physics: AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(16),
          child: Column(
            children: [
              if (announcement.isNotEmpty)
                Container(
                  width: double.infinity,
                  margin: EdgeInsets.only(bottom: 12),
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Color(0xFFFFF8E1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Color(0xFFFFE082)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.campaign, color: Colors.orange[800], size: 20),
                      SizedBox(width: 8),
                      Expanded(child: Text(announcement, style: TextStyle(fontSize: 13))),
                    ],
                  ),
                ),
              if (pendingReviews > 0 || pendingExchanges > 0 || unaccepted > 0)
                Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Row(
                      children: [
                        if (pendingReviews > 0)
                          Expanded(
                            child: ListTile(
                              dense: true,
                              leading: Icon(Icons.rate_review, color: Colors.orange),
                              title: Text('待审 $pendingReviews'),
                              onTap: () => Get.toNamed('/family/supervise'),
                            ),
                          ),
                        if (pendingExchanges > 0)
                          Expanded(
                            child: ListTile(
                              dense: true,
                              leading: Icon(Icons.card_giftcard, color: Colors.blue),
                              title: Text('兑换 $pendingExchanges'),
                              onTap: () => Get.toNamed('/reward'),
                            ),
                          ),
                        if (unaccepted > 0)
                          Expanded(
                            child: ListTile(
                              dense: true,
                              leading: Icon(Icons.description, color: Colors.green),
                              title: Text('承诺 $unaccepted'),
                              onTap: () => Get.toNamed('/promise'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              SizedBox(height: 12),
              Card(
                elevation: 4,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text('今日专注时长', style: TextStyle(fontSize: 16, color: Colors.grey[600])),
                      SizedBox(height: 10),
                      Obx(() {
                        return Text(
                          DateUtil.formatTime(_tomatoController.remainingSeconds.value),
                          style: TextStyle(fontSize: 48, fontWeight: FontWeight.bold, color: Color(0xFF667eea)),
                        );
                      }),
                      SizedBox(height: 10),
                      Obx(() {
                        return Text(
                          _tomatoController.statusText.value,
                          style: TextStyle(fontSize: 14, color: Colors.grey[500]),
                        );
                      }),
                      SizedBox(height: 8),
                      Text('全家今日打卡 $todayChecks 次', style: TextStyle(fontSize: 12, color: Colors.grey[500])),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 20),
              Row(
                children: [
                  Expanded(child: Text('我的宝贝', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                  TextButton(onPressed: () => Get.toNamed('/child/list'), child: Text('管理')),
                ],
              ),
              SizedBox(height: 10),
              Obx(() {
                if (_childController.isLoading.value) {
                  return Center(child: CircularProgressIndicator());
                }
                if (_childController.children.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: EdgeInsets.all(30),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.add_box, size: 36, color: Colors.grey[300]),
                            SizedBox(height: 10),
                            Text('还没有添加儿童', style: TextStyle(color: Colors.grey[500])),
                            TextButton(onPressed: () => Get.toNamed('/child/list'), child: Text('添加儿童')),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return GridView.builder(
                  shrinkWrap: true,
                  physics: NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 1.15,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: _childController.children.length,
                  itemBuilder: (context, index) {
                    final child = Safe.mapOf(_childController.children[index]);
                    final gender = _genderLabel(child['gender']);
                    final ageText = Safe.ageLabel(child['age']);
                    return Card(
                      elevation: 3,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Column(
                          children: [
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: Color(0xFFf093fb),
                                borderRadius: BorderRadius.circular(28),
                              ),
                              child: Center(
                                child: Text(Safe.initial(child), style: TextStyle(fontSize: 22, color: Colors.white)),
                              ),
                            ),
                            SizedBox(height: 8),
                            Text(Safe.name(child), style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                            Text(
                              gender.isEmpty ? ageText : '$ageText · $gender',
                              style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                            ),
                            SizedBox(height: 8),
                            Text(
                              '可用积分: ${Safe.asDouble(child['available_score'])}',
                              style: TextStyle(fontSize: 14, color: Color(0xFF667eea)),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              }),
              SizedBox(height: 20),
              Row(
                children: [
                  Expanded(child: Text('快捷入口', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                ],
              ),
              SizedBox(height: 10),
              GridView.builder(
                shrinkWrap: true,
                physics: NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  childAspectRatio: 1.0,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: _menuItems.length,
                itemBuilder: (context, index) {
                  final item = _menuItems[index];
                  final badge = item['badgeKey'] != null ? Safe.asInt(_summary[item['badgeKey']]) : 0;
                  return InkWell(
                    onTap: () => Get.toNamed(item['route']),
                    child: Column(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 50,
                              height: 50,
                              decoration: BoxDecoration(
                                color: item['color'],
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Center(child: Icon(item['icon'], size: 24, color: Colors.white)),
                            ),
                            if (badge > 0)
                              Positioned(
                                right: -4,
                                top: -4,
                                child: Container(
                                  padding: EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(10)),
                                  child: Text('$badge', style: TextStyle(color: Colors.white, fontSize: 10)),
                                ),
                              ),
                          ],
                        ),
                        SizedBox(height: 8),
                        Text(item['label'], style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final List<Map<String, dynamic>> _menuItems = [
  {'icon': Icons.visibility, 'label': '督导', 'route': '/family/supervise', 'color': Color(0xFFFF7043), 'badgeKey': 'pending_reviews'},
  {'icon': Icons.check_circle, 'label': '打卡', 'route': '/check', 'color': Color(0xFF667eea)},
  {'icon': Icons.timer, 'label': '番茄专注', 'route': '/tomato', 'color': Color(0xFFf5576c)},
  {'icon': Icons.card_giftcard, 'label': '奖励', 'route': '/reward', 'color': Color(0xFF4facfe), 'badgeKey': 'pending_exchanges'},
  {'icon': Icons.description, 'label': '承诺书', 'route': '/promise', 'color': Color(0xFF43e97b), 'badgeKey': 'unaccepted_promises'},
  {'icon': Icons.stars, 'label': '奖励配置', 'route': '/check/reward-config', 'color': Color(0xFFf5a623)},
  {'icon': Icons.bar_chart, 'label': '统计', 'route': '/stats', 'color': Color(0xFF764ba2)},
  {'icon': Icons.child_care, 'label': '儿童', 'route': '/child/list', 'color': Color(0xFFf093fb)},
];
