import 'package:flutter/material.dart';
import 'package:babygo_front/widgets/app_back_button.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/reward_controller.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/utils/date_util.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/widgets/child_dropdown.dart';
import 'package:babygo_front/widgets/app_text_field.dart';
import 'package:babygo_front/widgets/app_form_sheet.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:flutter/services.dart';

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
        leading: const AppBackButton(),
        title: Text('奖励管理'),
        backgroundColor: AppTokens.primary,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(kTextTabBarHeight),
          child: Obx(() {
            final pending = _pendingCount();
            return TabBar(
              controller: _tabController,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white.withOpacity(0.72),
              indicatorColor: Colors.white,
              indicatorWeight: 3,
              indicatorSize: TabBarIndicatorSize.label,
              dividerColor: Colors.transparent,
              tabs: [
                Tab(text: '奖励列表'),
                Tab(text: pending > 0 ? '兑换申请 $pending' : '兑换申请'),
                Tab(text: '积分流水'),
              ],
            );
          }),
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
              backgroundColor: AppTokens.primary,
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

  int _pendingCount() {
    return _rewardController.exchanges
        .where((e) => Safe.asInt(Safe.mapOf(e)['status'], 0) == 1)
        .length;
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
      // 待处理的排最前，已处理的自动沉底，家长不用翻着找。
      final exchanges = _rewardController.exchanges.map(Safe.mapOf).toList()
        ..sort((a, b) {
          final pa = Safe.asInt(a['status'], 0) == 1;
          final pb = Safe.asInt(b['status'], 0) == 1;
          if (pa != pb) return pa ? -1 : 1;
          return Safe.str(b['apply_time']).compareTo(Safe.str(a['apply_time']));
        });
      final pending = exchanges
          .where((e) => Safe.asInt(e['status'], 0) == 1)
          .length;
      return ListView.builder(
        padding: EdgeInsets.only(top: 4, bottom: 24),
        itemCount: exchanges.length + (pending == 0 ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == exchanges.length) {
            // 没有待处理时给一句明确的话，避免家长以为红点还在是没生效。
            return Padding(
              padding: EdgeInsets.fromLTRB(20, 24, 20, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_rounded, size: 18, color: Colors.green.shade400),
                  SizedBox(width: 6),
                  Text('没有待处理的兑换申请',
                      style: TextStyle(fontSize: 13, color: Colors.grey[500])),
                ],
              ),
            );
          }
          final exchange = exchanges[index];
          final status = Safe.asInt(exchange['status'], 0);
          final remark = Safe.str(exchange['remark']);
          final childName = Safe.str(exchange['child_name'], '宝贝');
          return Card(
            margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _childAvatar(exchange, childName),
                      SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              childName,
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                            SizedBox(height: 2),
                            Text(
                              '申请兑换 · ${DateUtil.formatDateTime(exchange['apply_time'])}',
                              style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                            ),
                          ],
                        ),
                      ),
                      _statusChip(status),
                    ],
                  ),
                  SizedBox(height: 12),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: Color(0xFFF4F7FC),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.card_giftcard_rounded, size: 18, color: Color(0xFF3B9EFF)),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            Safe.str(exchange['reward_name'], '奖励'),
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          '-${Safe.asDouble(exchange['required_score'])}积分',
                          style: TextStyle(fontSize: 14, color: Colors.orange),
                        ),
                      ],
                    ),
                  ),
                  if (remark.isNotEmpty) ...[
                    SizedBox(height: 10),
                    Text('备注: $remark', style: TextStyle(fontSize: 13, color: Colors.grey[600])),
                  ],
                  if (status == 1) ...[
                    SizedBox(height: 14),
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

  Widget _childAvatar(Map<String, dynamic> exchange, String name) {
    final url = Safe.str(exchange['child_avatar']);
    final initial = name.isEmpty ? '宝' : name.substring(0, 1);
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppTokens.primary.withOpacity(0.12),
        image: url.isEmpty
            ? null
            : DecorationImage(image: NetworkImage(url), fit: BoxFit.cover),
      ),
      child: url.isEmpty
          ? Text(initial,
              style: TextStyle(
                  color: AppTokens.primary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700))
          : null,
    );
  }

  Widget _statusChip(int status) {
    final color = _getStatusColor(status);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        _getStatusName(status),
        style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600),
      ),
    );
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

    showAppFormSheet(
      context: context,
      title: '添加奖励',
      subtitle: '孩子可以用星星积分来兑换',
      icon: Icons.card_giftcard_rounded,
      submitText: '添加奖励',
      children: [
        AppTextField(
          controller: nameController,
          label: '奖励名称',
          hint: '例如：周末去公园',
          prefixIcon: Icons.redeem_rounded,
          required: true,
          maxLength: 30,
          textInputAction: TextInputAction.next,
        ),
        AppTextField(
          controller: descController,
          label: '奖励描述',
          hint: '简单说明一下这个奖励',
          maxLines: 3,
          maxLength: 100,
        ),
        AppTextField(
          controller: scoreController,
          label: '所需积分',
          hint: '例如：20',
          prefixIcon: Icons.star_outline_rounded,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          maxLength: 4,
          required: true,
          textInputAction: TextInputAction.done,
          helperText: '孩子需要攒够这么多星星才能兑换',
        ),
      ],
      onSubmit: () async {
        final name = nameController.text.trim();
        final score = int.tryParse(scoreController.text.trim()) ?? 0;
        if (name.isEmpty) {
          Get.snackbar('请填写名称', '奖励名称不能为空',
              snackPosition: SnackPosition.BOTTOM);
          return false;
        }
        if (score <= 0) {
          Get.snackbar('积分不正确', '所需积分需要大于 0',
              snackPosition: SnackPosition.BOTTOM);
          return false;
        }
        final success = await _rewardController.createReward({
          'reward_name': name,
          'description': descController.text.trim(),
          'required_score': score,
        });
        Get.snackbar(
          success ? '成功' : '失败',
          success ? '奖励「$name」已添加' : '添加失败，请重试',
          snackPosition: SnackPosition.BOTTOM,
        );
        return success;
      },
    );
  }

  Future<void> _deleteReward(int id) async {
    if (id < 0) return;
    final confirm = await showAppConfirm(
      context: context,
      title: '删除这个奖励？',
      message: '删除后孩子就不能再兑换它了，已提交的申请不受影响。',
      confirmText: '删除',
      danger: true,
    );
    if (confirm == true) {
      final success = await _rewardController.deleteReward(id);
      Get.snackbar(success ? '成功' : '错误', success ? '删除成功' : '删除失败',
          snackPosition: SnackPosition.BOTTOM);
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
    showAppFormSheet(
      context: context,
      title: '驳回兑换申请',
      subtitle: '告诉孩子为什么这次不能兑换',
      icon: Icons.info_outline_rounded,
      accent: AppTokens.danger,
      submitText: '确认驳回',
      children: [
        AppTextField(
          controller: remarkController,
          label: '驳回原因',
          hint: '例如：这周星星还不够，下周再来试试',
          maxLines: 3,
          maxLength: 100,
          helperText: '不填写也可以直接驳回',
        ),
      ],
      onSubmit: () async {
        final success = await _rewardController.approveExchange(
          exchangeId,
          3,
          remarkController.text.trim(),
        );
        Get.snackbar(success ? '成功' : '错误', success ? '已驳回' : '操作失败',
            snackPosition: SnackPosition.BOTTOM);
        return success;
      },
    );
  }
}
