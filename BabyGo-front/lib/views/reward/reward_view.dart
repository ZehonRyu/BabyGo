import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/reward_controller.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/utils/date_util.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/widgets/child_dropdown.dart';

class RewardView extends StatefulWidget {
  @override
  _RewardViewState createState() => _RewardViewState();
}

class _RewardViewState extends State<RewardView> with SingleTickerProviderStateMixin {
  final RewardController _rewardController = Get.find();
  final ChildController _childController = Get.find();
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
      if (_tabController.index == 2) _ensureScoreFlows();
    });
    _init();
  }

  Future<void> _init() async {
    if (_childController.children.isEmpty) {
      await _childController.fetchChildren();
    }
    await _rewardController.fetchRewards();
    await _rewardController.fetchExchanges(null);
    _ensureScoreFlows();
  }

  void _ensureScoreFlows() {
    final id = Safe.asInt(_childController.selectedChild['id'], -1);
    if (id >= 0) _rewardController.fetchScoreFlows(id);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('奖励管理'),
        backgroundColor: Color(0xFF4facfe),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: '奖励列表'),
            Tab(text: '兑换申请'),
            Tab(text: '积分流水'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildRewardList(),
          _buildExchangeList(),
          _buildScoreFlow(),
        ],
      ),
      floatingActionButton: _tabController.index == 0
          ? FloatingActionButton(
              onPressed: _showAddRewardDialog,
              backgroundColor: Color(0xFF4facfe),
              child: Icon(Icons.add),
            )
          : null,
    );
  }

  Widget _buildRewardList() {
    return Obx(() {
      if (_rewardController.isLoading.value) {
        return Center(child: CircularProgressIndicator());
      }
      if (_rewardController.rewards.isEmpty) {
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.card_giftcard, size: 48, color: Colors.grey[300]),
              SizedBox(height: 16),
              Text('暂无奖励配置', style: TextStyle(color: Colors.grey[500])),
              TextButton(onPressed: _showAddRewardDialog, child: Text('添加奖励')),
            ],
          ),
        );
      }
      return ListView.builder(
        itemCount: _rewardController.rewards.length,
        itemBuilder: (context, index) {
          final reward = Safe.mapOf(_rewardController.rewards[index]);
          return Card(
            margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: Color(0xFF4facfe).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(child: Icon(Icons.card_giftcard, size: 30, color: Color(0xFF4facfe))),
                  ),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(Safe.str(reward['reward_name'], '未命名奖励'),
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        SizedBox(height: 4),
                        Text(Safe.str(reward['description'], '暂无描述'),
                            style: TextStyle(fontSize: 14, color: Colors.grey[600])),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      Text(
                        '${Safe.asDouble(reward['required_score'])}积分',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.green),
                      ),
                      IconButton(
                        icon: Icon(Icons.delete, color: Colors.red),
                        onPressed: () => _deleteReward(Safe.asInt(reward['id'], -1)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    });
  }

  Widget _buildExchangeList() {
    return Obx(() {
      if (_rewardController.exchanges.isEmpty) {
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.swap_horiz, size: 48, color: Colors.grey[300]),
              SizedBox(height: 16),
              Text('暂无兑换申请', style: TextStyle(color: Colors.grey[500])),
            ],
          ),
        );
      }
      return ListView.builder(
        itemCount: _rewardController.exchanges.length,
        itemBuilder: (context, index) {
          final exchange = Safe.mapOf(_rewardController.exchanges[index]);
          final status = Safe.asInt(exchange['status'], 0);
          final remark = Safe.str(exchange['remark']);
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
                          Safe.str(exchange['reward_name'], '奖励'),
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ),
                      Text(
                        '-${Safe.asDouble(exchange['required_score'])}积分',
                        style: TextStyle(fontSize: 16, color: Colors.orange),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        '状态: ${_getStatusName(status)}',
                        style: TextStyle(fontSize: 14, color: _getStatusColor(status)),
                      ),
                      SizedBox(width: 16),
                      Text(
                        DateUtil.formatDateTime(exchange['apply_time']),
                        style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                      ),
                    ],
                  ),
                  if (remark.isNotEmpty) ...[
                    SizedBox(height: 8),
                    Text('备注: $remark', style: TextStyle(fontSize: 14, color: Colors.grey[600])),
                  ],
                  if (status == 1) ...[
                    SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () => _approveExchange(Safe.asInt(exchange['id'], -1), 2),
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                            child: Text('同意', style: TextStyle(color: Colors.white)),
                          ),
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () => _rejectExchange(Safe.asInt(exchange['id'], -1)),
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                            child: Text('驳回', style: TextStyle(color: Colors.white)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );
    });
  }

  Widget _buildScoreFlow() {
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
                  Text('选择儿童', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  SizedBox(height: 10),
                  ChildDropdown(
                    controller: _childController,
                    onChanged: (child) {
                      final id = Safe.asInt(child['id'], -1);
                      if (id >= 0) _rewardController.fetchScoreFlows(id);
                    },
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 20),
          Obx(() {
            if (_rewardController.scoreFlows.isEmpty) {
              return Center(child: Text('暂无积分流水', style: TextStyle(color: Colors.grey[500])));
            }
            return ListView.builder(
              shrinkWrap: true,
              physics: NeverScrollableScrollPhysics(),
              itemCount: _rewardController.scoreFlows.length,
              itemBuilder: (context, index) {
                final flow = Safe.mapOf(_rewardController.scoreFlows[index]);
                // 后端字段：change_amount / created_at / description
                final amount = Safe.asDouble(
                  flow['change_amount'] ?? flow['score_change'],
                );
                final reason = Safe.str(
                  flow['description'] ?? flow['reason'],
                  Safe.str(flow['change_type'], '积分变动'),
                );
                final time = flow['created_at'] ?? flow['change_time'];
                return Card(
                  margin: EdgeInsets.symmetric(vertical: 5),
                  child: ListTile(
                    title: Text(reason),
                    subtitle: Text(DateUtil.formatDateTime(time)),
                    trailing: Text(
                      amount > 0 ? '+$amount' : '$amount',
                      style: TextStyle(color: amount > 0 ? Colors.green : Colors.red, fontWeight: FontWeight.w600),
                    ),
                  ),
                );
              },
            );
          }),
        ],
      ),
    );
  }

  String _getStatusName(int status) {
    switch (status) {
      case 1: return '待审核';
      case 2: return '已同意';
      case 3: return '已驳回';
      default: return '未知';
    }
  }

  Color _getStatusColor(int status) {
    switch (status) {
      case 1: return Colors.orange;
      case 2: return Colors.green;
      case 3: return Colors.red;
      default: return Colors.grey;
    }
  }

  void _showAddRewardDialog() {
    final nameController = TextEditingController();
    final descController = TextEditingController();
    final scoreController = TextEditingController();

    Get.dialog(
      AlertDialog(
        title: Text('添加奖励'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: InputDecoration(labelText: '奖励名称')),
            TextField(controller: descController, decoration: InputDecoration(labelText: '奖励描述'), maxLines: 2),
            TextField(
              controller: scoreController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: '所需积分'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: Text('取消')),
          TextButton(
            onPressed: () async {
              final name = nameController.text.trim();
              final score = int.tryParse(scoreController.text.trim()) ?? 0;
              if (name.isEmpty || score <= 0) {
                Get.snackbar('提示', '请填写完整信息', snackPosition: SnackPosition.BOTTOM);
                return;
              }
              final success = await _rewardController.createReward({
                'reward_name': name,
                'description': descController.text.trim(),
                'required_score': score,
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

  Future<void> _deleteReward(int id) async {
    if (id < 0) return;
    final confirm = await Get.dialog<bool>(
      AlertDialog(
        title: Text('确认删除'),
        content: Text('确定要删除这个奖励吗？'),
        actions: [
          TextButton(onPressed: () => Get.back(result: false), child: Text('取消')),
          TextButton(onPressed: () => Get.back(result: true), child: Text('确定')),
        ],
      ),
    );
    if (confirm == true) {
      final success = await _rewardController.deleteReward(id);
      Get.snackbar(success ? '成功' : '错误', success ? '删除成功' : '删除失败', snackPosition: SnackPosition.BOTTOM);
    }
  }

  Future<void> _approveExchange(int exchangeId, int status) async {
    if (exchangeId < 0) return;
    final success = await _rewardController.approveExchange(exchangeId, status, '');
    Get.snackbar(success ? '成功' : '错误', success ? '操作成功' : '操作失败', snackPosition: SnackPosition.BOTTOM);
  }

  void _rejectExchange(int exchangeId) {
    if (exchangeId < 0) return;
    final remarkController = TextEditingController();
    Get.dialog(
      AlertDialog(
        title: Text('驳回兑换'),
        content: TextField(
          controller: remarkController,
          decoration: InputDecoration(labelText: '驳回原因（可选）'),
          maxLines: 2,
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: Text('取消')),
          TextButton(
            onPressed: () async {
              final success = await _rewardController.approveExchange(
                exchangeId, 3, remarkController.text.trim(),
              );
              if (success) {
                Get.back();
                Get.snackbar('成功', '已驳回', snackPosition: SnackPosition.BOTTOM);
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
