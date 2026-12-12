import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:babygo_front/controllers/bond_controller.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/services/executor_service.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/utils/bond_labels.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/widgets/relation_ui.dart';
import 'package:babygo_front/widgets/star_bubble.dart';

/// 一起自律：伴侣、家人、朋友共用同一套页面。
/// 文案按「关系类型 + 我在哪一端」生成，不出现「监督者」这类职位口吻；
/// 发起方看到的是「约定 + 履行状态 + 时间币」，不是对方的使用明细。
class BondView extends StatefulWidget {
  /// 孩子独立账号（家庭关系里被陪伴的一方）进入时置 true：只保留确认约定、申请兑换，
  /// 不显示绑定/邀请入口，避免出现点了也 403 的按钮。
  final bool supervised;

  const BondView({super.key, this.supervised = false});

  @override
  State<BondView> createState() => _BondViewState();
}

class _BondViewState extends State<BondView> {
  final BondController c = Get.find();
  final ApiService _api = Get.find();
  final ExecutorService _executor = ExecutorService();
  Map<String, int> _usage = {};
  bool _usageLoading = false;
  List<dynamic> _evidencePending = const [];

  @override
  void initState() {
    super.initState();
    c.refreshBonds();
    _loadUsage();
    _loadEvidencePending();
  }

  Future<void> _loadEvidencePending() async {
    try {
      final rows = await _api.getPendingEvidence();
      if (mounted) setState(() => _evidencePending = rows);
    } catch (_) {}
  }

  Future<void> _reviewEvidence(int recordId, String action) async {
    try {
      await _api.reviewEvidence(recordId, action,
          comment: action == 'approve' ? '看到了' : '证据不够清楚');
      Get.snackbar('完成', action == 'approve' ? '已通过并发星' : '已拒绝',
          snackPosition: SnackPosition.BOTTOM);
      await _loadEvidencePending();
    } catch (_) {
      Get.snackbar('错误', '审核失败', snackPosition: SnackPosition.BOTTOM);
    }
  }

  /// 本机聚合使用时长（仅本机自律统计，不上传、不给对方看）。
  Future<void> _loadUsage() async {
    if (!_executor.supported) return;
    setState(() => _usageLoading = true);
    try {
      final minutes = await _executor.usageMinutes(days: 1);
      if (mounted) setState(() => _usage = minutes);
    } finally {
      if (mounted) setState(() => _usageLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: RelationAppBar(
        title: '一起自律',
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () async {
              await c.refreshBonds();
              await _loadEvidencePending();
            },
          ),
          // 关系是异步加载的，菜单必须跟着 observable 走，否则第一次进页面不出现
          Obx(() => (!widget.supervised && c.currentBondId > 0)
              ? _moreMenu()
              : const SizedBox.shrink()),
          if (widget.supervised)
            IconButton(
              tooltip: '切换账号',
              icon: const Icon(Icons.logout),
              onPressed: () async {
                final ok = await Get.dialog<bool>(
                  AlertDialog(
                    title: const Text('退出登录'),
                    content: const Text('退出后需要重新输入手机号和验证码。'),
                    actions: [
                      TextButton(onPressed: () => Get.back(result: false), child: const Text('取消')),
                      TextButton(onPressed: () => Get.back(result: true), child: const Text('退出')),
                    ],
                  ),
                );
                if (ok != true) return;
                Get.find<UserController>().logout();
                Get.offAllNamed('/login');
              },
            ),
        ],
      ),
      // 这一页的右下角就是那颗星：想到什么约定，直接和 AI 说
      floatingActionButton: widget.supervised
          ? null
          : StarBubbleFab(onOpen: () async {
              final applied = await openStarBubble(kidMode: false);
              if (applied == true) await c.refreshDetail();
            }),
      body: Obx(() {
        if (c.loading.value && c.bonds.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (c.bonds.isEmpty) return _empty();
        return RefreshIndicator(
          onRefresh: () async {
            await c.refreshBonds();
            await _loadEvidencePending();
          },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.supervised) ...[
                _supervisedHint(),
                const SizedBox(height: 12),
              ],
              if (c.bonds.length > 1) ...[
                _bondSwitcher(),
                const SizedBox(height: 12),
              ],
              _memberStrip(),
              if (c.bonds.isNotEmpty) _guardianRow(),
              const SizedBox(height: 12),
              if (c.isPending) ...[
                _pendingBar(),
                const SizedBox(height: 60),
              ] else ...[
                _starRow(),
                const SizedBox(height: 10),
                _creditCard(),
                const SizedBox(height: 16),
                _promiseSection('joint'),
                const SizedBox(height: 16),
                _promiseSection('solo'),
                const SizedBox(height: 16),
                if (_hasSupervise) ...[
                  _commitmentSection(),
                  const SizedBox(height: 16),
                ],
                if (_evidencePending.isNotEmpty) ...[
                  _evidencePendingCard(),
                  const SizedBox(height: 16),
                ],
                _redeemSection(),
                const SizedBox(height: 16),
                _usageCard(),
                const SizedBox(height: 16),
                _eventSection(),
                const SizedBox(height: 60),
              ],
            ],
          ),
        );
      }),
    );
  }

  /// 孩子端说明：这里只能确认与申请，不能改规则。
  Widget _supervisedHint() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTokens.kidPink.withOpacity(0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.shield_moon_outlined, size: 20, color: AppTokens.kidPrimary),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              '你在这段关系里是被陪伴的一方：可以确认约定、申请兑换；规则由对方设定。',
              style: TextStyle(fontSize: 12.5, height: 1.5, color: AppTokens.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  /// 待确认：对等关系必须对方点头才算数。这里只放两个动作，不摆别的入口。
  /// 一条关系上能做的事：记录册、设备、结束。不摊在页面上，避免入口越来越多。
  Widget _moreMenu() {
    final bond = c.currentBond['bond'];
    final isFamily = bond is Map && bond['bond_type'] == 'family';
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_horiz),
      onSelected: (value) {
        if (value == 'journal') {
          Get.toNamed('/bond/journal');
        } else if (value == 'device') {
          _showDevicePanel();
        } else if (value == 'end') {
          _confirmEnd(isFamily);
        } else if (value == 'partner') {
          _showPartnerSheet(context);
        } else if (value == 'join') {
          _showJoinDialog();
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(value: 'journal', child: Text('这段的记录册')),
        PopupMenuItem(value: 'device', child: Text(isFamily ? '这台设备' : '对方的设备')),
        const PopupMenuItem(value: 'partner', child: Text('再加一个人')),
        const PopupMenuItem(value: 'join', child: Text('我有邀请码')),
        PopupMenuItem(
          value: 'end',
          child: Text(isFamily ? '移除这台设备' : '结束这段约定'),
        ),
      ],
    );
  }

  /// 结束是不可逆的（账会清零），所以必须说清后果再点。
  Future<void> _confirmEnd(bool isFamily) async {
    final title = isFamily ? '移除这台设备' : '结束这段约定';
    final body = isFamily
        ? '移除后，孩子这台手机立刻退出小孩视图，约定停止，这段关系里的时间币清零。\n'
            '记录册会保留，你们随时还能翻。'
        : '结束后双方同时失效，约定停止，这段关系里的时间币清零。\n'
            '记录册会保留只读，你们随时还能翻。';
    final ok = await Get.dialog<bool>(AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Get.back(result: false), child: const Text('再想想')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppTokens.danger),
          onPressed: () => Get.back(result: true),
          child: Text(title),
        ),
      ],
    ));
    if (ok != true) return;
    final done = await c.endBond();
    Get.snackbar(done ? '已结束' : '失败',
        done ? '记录册还在，随时能翻' : '网络异常，请重试',
        snackPosition: SnackPosition.BOTTOM);
  }

  /// 设备状态：只说「多久没连上」和「最后一次在哪」，不说「孩子卸载了」。
  /// 系统分不出卸载、关机、没网、手机丢了，指控一句就错了。
  Future<void> _showDevicePanel() async {
    final status = await c.deviceStatus();
    if (!mounted) return;
    if (status['has_device'] != true) {
      final bond = c.currentBond['bond'];
      final isFamily = bond is Map && bond['bond_type'] == 'family';
      if (isFamily) {
        final code = await c.createDeviceCode();
        if (!mounted) return;
        if (code != null && code.isNotEmpty) {
          _showCodeDialog('把这台手机交给孩子', code,
              '在孩子的手机上输入这 6 位码，10 分钟内有效，只能用一次。');
        } else {
          Get.snackbar('还没有设备', '先让孩子那台手机用设备码激活一次',
              snackPosition: SnackPosition.BOTTOM);
        }
      } else {
        Get.snackbar('还没有状态', '对方还没有在这段关系里上报过设备状态',
            snackPosition: SnackPosition.BOTTOM);
      }
      return;
    }
    final hours = status['hours_offline'];
    final last = status['last_seen_at']?.toString() ?? '';
    final loc = status['last_location'];
    final sharing = status['share_location'] == true;
    final bond = c.currentBond['bond'];
    final isFamily = bond is Map && bond['bond_type'] == 'family';
    Get.dialog(AlertDialog(
      title: Text(isFamily ? '这台设备' : '对方的设备'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(hours == null ? '还没有连过' : '最后连上：$hours 小时前',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          if (last.isNotEmpty)
            Text('时间：${last.replaceFirst('T', ' ').split('.').first}',
                style: const TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
          const SizedBox(height: 12),
          if (sharing && loc is Map && loc['text'] != null) ...[
            const Text('最后位置', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('${loc['text']}', style: const TextStyle(fontSize: 13)),
          ] else if (!sharing)
            const Text('这一期没有开位置共享',
                style: TextStyle(fontSize: 12, color: AppTokens.textSecondary))
          else
            const Text('对方还没有上报过位置',
                style: TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
          const SizedBox(height: 12),
          const Text(
            '位置只在本期约定开启时上报，到期或结束会立刻清除。设备状态只说明多久没连上——卸载、关机、没网、手机丢了，系统分不出来。',
            style: TextStyle(fontSize: 12, color: AppTokens.textSecondary, height: 1.5),
          ),
        ],
      ),
      actions: [
        if (isFamily)
          TextButton(
            onPressed: () {
              Get.back();
              _showDeviceCode();
            },
            child: const Text('重新生成码'),
          ),
        TextButton(onPressed: () => Get.back(), child: const Text('知道了')),
      ],
    ));
  }

  Widget _pendingBar() {
    final awaiting = c.awaitingMe;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTokens.primary.withOpacity(0.07),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(awaiting ? Icons.mark_email_unread_outlined : Icons.schedule_outlined,
                  size: 22, color: AppTokens.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  awaiting ? '${c.peerName} 想和你一起守约' : '已邀请 ${c.peerName}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w500, color: AppTokens.textPrimary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            awaiting
                ? '同意之后这段约定才开始算数。同意之前，双方互相看不到任何记录。'
                : '对方确认后，约定、时间币和记录才会开始。在那之前你们互相看不到任何东西。',
            style: const TextStyle(fontSize: 13, height: 1.55, color: AppTokens.textSecondary),
          ),
          if (awaiting) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final err = await c.rejectLink();
                      if (err.isNotEmpty) {
                        Get.snackbar('操作失败', err, snackPosition: SnackPosition.BOTTOM);
                      }
                    },
                    child: const Text('拒绝'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () async {
                      final err = await c.acceptLink();
                      Get.snackbar(
                        err.isEmpty ? '已同意' : '确认失败',
                        err.isEmpty ? '现在可以一起定第一条约定了' : err,
                        snackPosition: SnackPosition.BOTTOM,
                      );
                    },
                    child: const Text('同意'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _empty() {
    if (widget.supervised) {
      return const RelationEmpty(
        icon: Icons.hourglass_empty_rounded,
        color: RelationPalette.peer,
        title: '还没有收到家人的邀请',
        hint: '请家长在「一起自律」里用邀请码把你加入家庭',
      );
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RelationEmpty(
            icon: Icons.people_outline_rounded,
            color: RelationPalette.peer,
            title: bondEmptyTitle,
            hint: bondEmptySubtitle,
            actionLabel: '新建约定',
            onAction: () => _showPartnerSheet(Get.context!),
          ),
          TextButton(
            onPressed: () => _showJoinDialog(),
            child: const Text('我有邀请码'),
          ),
        ],
      ),
    );
  }

  /// 家庭关系里再加一位家人：只有发起人且关系类型是 family 时才显示。
  Widget _guardianRow() {
    final bond = c.currentBond['bond'];
    if (bond is! Map || bond['bond_type'] != 'family') return const SizedBox.shrink();
    if (c.currentBond['role'] != 'owner') return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Icon(Icons.group_outlined, size: 18, color: AppTokens.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text('这条约定还可以加一位家人，一起见证',
                style: TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
          ),
          TextButton(onPressed: () => _inviteGuardian(), child: const Text('邀请')),
        ],
      ),
    );
  }

  Widget _bondSwitcher() {
    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: c.bonds.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final b = Map<String, dynamic>.from(c.bonds[i] as Map);
          final selected = b['bond']?['id'] == c.currentBond['bond']?['id'];
          final raw = bondRelationLabel(
            b['bond']?['bond_type']?.toString(),
            b['role']?.toString(),
            b['peer_name']?.toString(),
          );
          // 待确认的关系必须一眼看得出来，否则用户会以为已经绑上了
          final label = b['state']?.toString() == 'pending' ? '$raw · 待确认' : raw;
          // 选中只靠底色和字色区分，不加勾：勾会占掉一段宽度，
          // 把「与 man1 的约定」这类标签挤成两行。
          return ChoiceChip(
            label: Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
            ),
            selected: selected,
            showCheckmark: false,
            backgroundColor: Colors.white,
            selectedColor: AppTokens.primary.withOpacity(0.12),
            labelStyle: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? AppTokens.primary : AppTokens.textSecondary,
            ),
            side: BorderSide(
              color: selected
                  ? AppTokens.primary.withOpacity(0.45)
                  : const Color(0xFFE3E6EF),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            onSelected: (_) => c.selectBond(b),
          );
        },
      ),
    );
  }

  /// 本机自律统计：只展示聚合时长，明确标注「不上传、对方看不到」。
  Widget _usageCard() {
    final totalMinutes = _usage.values.fold<int>(0, (sum, m) => sum + m);
    final supported = _executor.supported;
    return RelationCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.insights, color: AppTokens.primary, size: 20),
                const SizedBox(width: 8),
                const Text('本机使用时长', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.refresh, size: 18),
                  tooltip: '刷新',
                  onPressed: _loadUsage,
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (!supported)
              const Text('当前平台不支持使用时长统计', style: TextStyle(color: Colors.grey)),
            if (supported && _usageLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(),
              ),
            if (supported && !_usageLoading)
              Text(
                _usage.isEmpty
                    ? '暂无数据（iOS 不向第三方开放单 App 时长）'
                    : '今日合计 ${totalMinutes} 分钟，覆盖 ${_usage.length} 个应用',
                style: const TextStyle(fontSize: 14),
              ),
            const SizedBox(height: 6),
            const Text(
              '仅在本机展示，不会上传，对方看不到你用了哪些应用',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
        ],
      ),
    );
  }

  Widget _creditCard() {
    return RelationCard(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Container(
            width: 52, height: 52,
              decoration: BoxDecoration(
                color: AppTokens.accent.withOpacity(0.15),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Icons.schedule, color: AppTokens.accent, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('时间币余额', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text('${c.balance}',
                          style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: AppTokens.textPrimary)),
                      const SizedBox(width: 4),
                      const Text('分钟', style: TextStyle(fontSize: 14, color: AppTokens.textSecondary)),
                    ],
                  ),
                ],
              ),
            ),
            if (c.isSupervisor)
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  // 之前写死 96 宽，四个字加上默认内边距正好放不下，会被折成两行
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => _showGrantDialog(context),
                child: const Text(
                  '奖励时间',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(fontSize: 13),
                ),
              ),
        ],
      ),
    );
  }

  Widget _evidencePendingCard() {
    return RelationCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.photo_camera_outlined,
                  size: 18, color: AppTokens.primary),
              const SizedBox(width: 8),
              Text('照片证据待审 (${_evidencePending.length})',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 10),
          ..._evidencePending.map(
            (raw) => _evidenceTile(Map<String, dynamic>.from(raw as Map)),
          ),
        ],
      ),
    );
  }

  Widget _evidenceTile(Map<String, dynamic> r) {
    final images = List<dynamic>.from(
      r['image_urls'] is List ? r['image_urls'] : const [],
    );
    final ai = (r['ai_status'] ?? 'none').toString();
    final aiWord = ai == 'pass'
        ? 'AI：做到'
        : ai == 'fail'
            ? 'AI：没做到'
            : 'AI：不确定';
    final id = r['id'] is int ? r['id'] as int : int.tryParse('${r['id']}');
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTokens.primary.withOpacity(0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (images.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(Safe.str(images.first),
                      width: 56, height: 56, fit: BoxFit.cover),
                ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$aiWord · 待发 ${r['pending_score'] ?? 0} 星',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    if ((r['promise_text'] ?? '').toString().isNotEmpty)
                      Text(r['promise_text'].toString(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11.5, color: AppTokens.textSecondary)),
                    if ((r['ai_reason'] ?? '').toString().isNotEmpty)
                      Text(r['ai_reason'].toString(),
                          style: const TextStyle(
                              fontSize: 11.5, color: AppTokens.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: id == null
                      ? null
                      : () => _reviewEvidence(id, 'reject'),
                  child: const Text('没做到'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: id == null
                      ? null
                      : () => _reviewEvidence(id, 'approve'),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: AppTokens.primary),
                  child: const Text('做到了'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _commitmentSection() {
    // 这里只放旧的监督型（设备管控）。共同/单人的约定在上面各自成区，
    // 不过滤会把同一条画两遍。
    final rows = c.commitments
        .map((e) => Map<String, dynamic>.from(e as Map))
        .where((m) => (m['mode'] ?? 'supervise').toString() == 'supervise')
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('设备约定', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            if (c.isSupervisor)
              TextButton.icon(
                onPressed: () => _showCommitmentDialog(context),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('设定'),
              ),
          ],
        ),
        if (rows.isEmpty)
          _hint('还没有设备上的约定。设定后需对方确认才生效。'),
        ...rows.map(_commitmentCard),
      ],
    );
  }

  Widget _commitmentCard(Map<String, dynamic> item) {
    final status = (item['status'] ?? 'pending').toString();
    final accepted = item['accepted'] == true;
    Color statusColor;
    switch (status) {
      case 'active': statusColor = AppTokens.success; break;
      case 'rejected': statusColor = AppTokens.danger; break;
      default: statusColor = Colors.orange;
    }
    Map<String, dynamic> rules = {};
    try {
      rules = Map<String, dynamic>.from(jsonDecode((item['rules_json'] ?? '{}').toString()));
    } catch (_) {}

    return RelationCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(item['title'] ?? '约定',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(_statusLabel(status),
                      style: TextStyle(fontSize: 12, color: statusColor)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text('每日专注 ${rules['daily_minutes'] ?? 60} 分钟 · '
                '${_categoryText(rules['blocked_categories']) ?? '娱乐应用'} 限制'
                '${rules['family_selection'] != null ? ' · 已选系统应用' : ''}'
                '${(rules['blocked_packages'] as List?)?.isNotEmpty == true ? ' · ${(rules['blocked_packages'] as List).length} 个 App' : ''}',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
            const SizedBox(height: 6),
            _periodLine(item),
            if (status == 'active') ...[
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: item['ai_auto_reward'] == true,
                activeColor: AppTokens.primary,
                title: const Text('AI 自动发星',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: const Text(
                  '照片证据判「做到」才发；时间币仍要真人结算',
                  style: TextStyle(fontSize: 11, color: AppTokens.textSecondary),
                ),
                onChanged: (v) async {
                  final id = item['id'] is int
                      ? item['id'] as int
                      : int.tryParse('${item['id']}');
                  if (id == null) return;
                  try {
                    await _api.setEvidenceAutoReward('commitment', id, v);
                    setState(() => item['ai_auto_reward'] = v);
                    Get.snackbar('已保存', v ? 'AI 可以对这条约定自动发星' : '已改回人工审核',
                        snackPosition: SnackPosition.BOTTOM);
                  } catch (_) {
                    Get.snackbar('没保存上', '稍后再试',
                        snackPosition: SnackPosition.BOTTOM);
                  }
                },
              ),
            ],
            const SizedBox(height: 12),
            _commitmentActions(c, item, status, accepted, rules),
        ],
      ),
    );
  }

  /// 卡片上到底能不能点，取决于「这事该谁做」。
  ///
  /// 之前只有非监督方才有按钮，于是发起方（owner）看到一张「待确认」的卡片，
  /// 上面没有任何可点的东西——写错了撤回不了，对方不确认就只能一直挂着。
  /// 现在两头都给出路：等对方确认时能撤回或催一下；轮到自己确认时按钮看得见。
  Widget _commitmentActions(BondController c, Map<String, dynamic> item,
      String status, bool accepted, Map<String, dynamic> rules) {
    final id = item['id'] is int ? item['id'] as int : int.tryParse('${item['id']}');
    if (id == null) return const SizedBox.shrink();
    // 谁定的：creator_id 等于对方 id 就是对方定的。
    // 对等关系里两端都是 owner，光看角色分不出发起方，所以认 id。
    final creator = item['creator_id'];
    final peer = c.peerId;
    final mine = peer == null
        ? c.isSupervisor
        : creator != null && '${creator}' != '${peer}';

    // 1) 已经生效：本人可以本机解除
    if (accepted && status == 'active') {
      return Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: () async {
            final ok = await c.revokeLocally(id);
            if (Get.context != null) {
              Get.snackbar(ok ? '已解除' : '没解除',
                  ok ? '本机限制已撤销' : '稍后再试',
                  snackPosition: SnackPosition.BOTTOM);
            }
          },
          icon: const Icon(Icons.link_off, size: 16),
          label: const Text('本机解除', style: TextStyle(fontSize: 12.5)),
        ),
      );
    }

    // 2) 还没生效：分清「等对方」和「等我」。
    //    只处理 pending——撤回/结束过的（ended）、被拒的（rejected）就别再给按钮了，
    //    否则一张「已结束」的卡片下面还挂着「撤回」，点了只会得到错误。
    if (status == 'pending' && !accepted) {
      if (mine) {
        // 我定的，等对方点头：给撤回的出口，别让它无声挂着
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('等${c.peerName}确认',
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600)),
            TextButton.icon(
              onPressed: () async {
                final sure = await Get.dialog<bool>(AlertDialog(
                  title: const Text('撤回这条约定'),
                  content: Text('「${item['title'] ?? '约定'}」还没生效，撤回后对方就看不到了。'),
                  actions: [
                    TextButton(
                        onPressed: () => Get.back(result: false),
                        child: const Text('留着')),
                    FilledButton(
                        onPressed: () => Get.back(result: true),
                        child: const Text('撤回')),
                  ],
                ));
                if (sure != true) return;
                final ok = await c.endCommitment(id);
                if (Get.context != null) {
                  Get.snackbar(ok ? '已撤回' : '没撤回',
                      ok ? '这条约定已经收回' : '稍后再试',
                      snackPosition: SnackPosition.BOTTOM);
                }
              },
              icon: const Icon(Icons.undo, size: 16),
              label: const Text('撤回', style: TextStyle(fontSize: 12.5)),
            ),
          ],
        );
      }

      // 对方定的，轮到我点头：这是我自己的授权，说清楚再按
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            height: 40,
            child: FilledButton(
              onPressed: () async {
                // 本机执行器能用才谈得上「生效」，用不了就别骗人说生效了
                final ok = await c.accept(id);
                if (!ok) {
                  if (Get.context != null) {
                    Get.snackbar('确认失败', '这条约定可能已被撤回，退出去重新进来看看',
                        snackPosition: SnackPosition.BOTTOM);
                  }
                  return;
                }
                final applied = await c.applyLocally(id, rules);
                if (Get.context == null) return;
                Get.snackbar(
                  applied ? '已生效' : '已确认，但没在本机限制',
                  applied
                      ? '这一期从现在开始算'
                      : '这台设备不支持应用限制，约定已记录，但拦不住 App',
                  snackPosition: SnackPosition.BOTTOM,
                );
              },
              child: const Text('我同意，从现在开始',
                  style: TextStyle(fontSize: 13.5)),
            ),
          ),
          const SizedBox(height: 6),
          Text('只有你能确认。同意后规则在本机执行，对方只看得到你有没有做到。',
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500)),
        ],
      );
    }

    return const SizedBox.shrink();
  }

  /// 一期是产品的节奏：没有期，关系会静默腐烂。
  /// 到期自动结算，也可以提前结算；结算后可以续一期，断签不算失败。
  Widget _periodLine(Map<String, dynamic> item) {
    final status = (item['status'] ?? '').toString();
    final round = item['round_no'] ?? 1;
    final totalDays = item['period_days'] ?? 7;
    final endRaw = item['period_end']?.toString();
    DateTime? end;
    if (endRaw != null && endRaw.isNotEmpty) end = DateTime.tryParse(endRaw);
    final left = end == null ? null : end.difference(DateTime.now()).inDays;

    String text;
    if (status == 'settled') {
      text = '第 $round 期已结算，共 $totalDays 天';
    } else if (left == null) {
      text = '第 $round 期 · $totalDays 天';
    } else if (left < 0) {
      text = '第 $round 期已到期，下次打开时自动结算';
    } else {
      text = '第 $round 期 · 还剩 ${left + 1} 天';
    }

    final id = item['id'] is int ? item['id'] as int : int.parse('${item['id']}');
    return Row(
      children: [
        Icon(Icons.event_repeat_rounded, size: 14, color: AppTokens.textSecondary),
        const SizedBox(width: 5),
        Expanded(
          child: Text(text,
              style: const TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
        ),
        if (status == 'active' && c.isSupervisor)
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 30),
            ),
            onPressed: () async {
              final ok = await Get.dialog<bool>(AlertDialog(
                title: const Text('现在结算这一期？'),
                content: const Text('结算后这一期就算过去了，可以再开新的一期。'
                    '做到几天算几天，不会白干。'),
                actions: [
                  TextButton(onPressed: () => Get.back(result: false), child: const Text('取消')),
                  FilledButton(onPressed: () => Get.back(result: true), child: const Text('结算')),
                ],
              ));
              if (ok != true) return;
              final done = await c.settle(id);
              Get.snackbar(done ? '已结算' : '结算失败',
                  done ? '记录册里多了一页' : '网络异常，请重试',
                  snackPosition: SnackPosition.BOTTOM);
            },
            child: const Text('结算', style: TextStyle(fontSize: 12)),
          ),
        if (status == 'settled' && c.isSupervisor)
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 30),
            ),
            onPressed: () async {
              final done = await c.renew(id);
              Get.snackbar(done ? '已开新一期' : '失败',
                  done ? '内容照旧，需要对方重新确认' : '网络异常，请重试',
                  snackPosition: SnackPosition.BOTTOM);
            },
            child: const Text('再来一期', style: TextStyle(fontSize: 12)),
          ),
      ],
    );
  }

  Widget _redeemSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('兑换申请', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            if (!c.isSupervisor)
              TextButton.icon(
                onPressed: () => _showRedeemDialog(context),
                icon: const Icon(Icons.redeem, size: 18),
                label: const Text('申请'),
              ),
          ],
        ),
        if (c.redemptions.isEmpty) _hint('还没有兑换申请。'),
        ...c.redemptions.map((e) => _redeemCard(Map<String, dynamic>.from(e as Map))),
      ],
    );
  }

  Widget _redeemCard(Map<String, dynamic> item) {
    final status = (item['status'] ?? 'pending').toString();
    return RelationCard(
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppTokens.primary.withOpacity(0.12),
          child: Icon(Icons.schedule, color: AppTokens.primary, size: 20),
        ),
        title: Text('兑换 ${item['credit_amount']} 分钟娱乐时长'),
        subtitle: Text('状态：${_statusLabel(status)}'),
        trailing: (c.isSupervisor && status == 'pending')
            ? SizedBox(
                width: 130,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(width: 60, height: 34,
                      child: TextButton(
                        onPressed: () => c.review(item['id'] is int ? item['id'] : int.parse('${item['id']}'), false),
                        child: const Text('拒绝', style: TextStyle(fontSize: 12)),
                      )),
                    SizedBox(width: 60, height: 34,
                      child: FilledButton(
                        onPressed: () => c.review(item['id'] is int ? item['id'] : int.parse('${item['id']}'), true),
                        child: const Text('批准', style: TextStyle(fontSize: 12)),
                      )),
                  ],
                ),
              )
            : null,
      ),
    );
  }

  Widget _eventSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('见证记录', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        if (c.events.isEmpty) _hint('暂无状态变化记录。'),
        ...c.events.take(8).map((e) {
          final ev = Map<String, dynamic>.from(e as Map);
          final type = '${ev['event_type'] ?? ''}';
          return ListTile(
            dense: true,
            leading: Icon(Icons.circle, size: 8, color: _eventColor(type)),
            title: Text(_eventText(ev), style: const TextStyle(fontSize: 13)),
            trailing: Text(_eventTime(ev['created_at']),
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
          );
        }),
      ],
    );
  }

  Widget _hint(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(text, style: TextStyle(fontSize: 13, color: Colors.grey.shade500)),
      );

  String _statusLabel(String s) {
    switch (s) {
      case 'active': return '生效中';
      case 'pending': return '待确认';
      case 'approved': return '已批准';
      case 'rejected': return '已拒绝';
      case 'ended': return '已结束';
      case 'settled': return '已结算';
      case 'fulfilled': return '已兑现';
      default: return s;
    }
  }

  /// 分类是后端/规则里的英文键（social、game、video），界面上要说人话。
  String? _categoryText(dynamic raw) {
    if (raw is! List || raw.isEmpty) return null;
    return raw.map((e) => _categoryLabel('$e')).join('、');
  }

  String _categoryLabel(String key) {
    switch (key) {
      case 'social': return '社交';
      case 'game': return '游戏';
      case 'video': return '视频';
      case 'shopping': return '购物';
      case 'reading': return '阅读';
      case 'tool': return '工具';
      case 'other': return '其他';
      default: return '娱乐';
    }
  }

  /// 事件类型是后端的机器标识（bond_accepted 这种），用户看不懂，
  /// 所以每个都要有一句中文；漏了的也不要把英文标识甩到界面上。
  String _eventLabel(String e) {
    switch (e) {
      // 不写「你/对方」：孩子会话和家长会话共用同一账号 id，
      // 按 id 猜人称会猜错，换成不指向具体人的说法。
      case 'bond_accepted': return '邀请已被接受，约定生效';
      case 'bond_rejected': return '邀请被拒绝';
      case 'commitment_accepted': return '自律约定已确认';
      case 'commitment_set': return '收到一份新的自律约定';
      case 'commitment_ended': return '这段约定已结束';
      case 'grant': return '约定授权生效';
      case 'settle': return '这一期结算完成';
      case 'revoke': return '本机限制被解除';
      case 'service_off': return '守护服务停止';
      case 'uninstall': return '检测到卸载或长期离线';
      case 'login': return '重新登录';
      case 'logout': return '已登出';
      case 'breach': return '承诺中断';
      case 'fulfill': return '承诺完成';
      case 'expire': return '承诺到期';
      case 'redemption_reviewed': return '兑换申请已处理';
      case 'location_on': return '开启了位置共享';
      case 'location_off': return '关闭了位置共享';
      default: return '状态有更新';
    }
  }

  /// 能读出细节就补一句（第几期、达标没有、结算多少分钟），读不出就只留标题。
  String _eventText(Map<String, dynamic> ev) {
    final type = '${ev['event_type'] ?? ''}';
    final label = _eventLabel(type);
    final detail = _eventDetail(type, ev['detail_json']);
    return detail.isEmpty ? label : '$label · $detail';
  }

  String _eventDetail(String type, dynamic raw) {
    if (raw is! String || raw.trim().isEmpty) return '';
    Map<String, dynamic> d;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return '';
      d = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return '';
    }
    if (type == 'settle') {
      final round = _intOf(d['round_no']);
      final credit = _intOf(d['credit']);
      final head = round > 0 ? '第 $round 期' : '';
      final tail = d['passed'] == true ? '达标' : '未达标';
      return credit > 0 ? '$head$tail，${credit} 分钟' : '$head$tail';
    }
    return '';
  }

  int _intOf(dynamic v) =>
      v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

  /// created_at 少了字段时不要抛异常，原样显示也比崩掉好。
  String _eventTime(dynamic raw) {
    final s = '${raw ?? ''}'.replaceFirst('T', ' ');
    return s.length >= 16 ? s.substring(0, 16) : s;
  }

  Color _eventColor(String e) {
    return ['revoke', 'service_off', 'uninstall', 'logout', 'breach', 'bond_rejected']
            .contains(e)
        ? AppTokens.danger
        : AppTokens.success;
  }

  /// 一级三选：问的是「怎么一起」，不是「你是谁」。
  /// 情侣、朋友、家长看到的是同一个入口，没人会走错门。
  void _showPartnerSheet(BuildContext context) {
    Get.bottomSheet(
      Material(
        color: Theme.of(context).cardColor,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text('新建约定',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    SizedBox(height: 4),
                    Text('选一种一起的方式',
                        style: TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
                  ],
                ),
              ),
              ListTile(
                leading: const Icon(Icons.favorite_outline),
                title: const Text('一起守约'),
                subtitle: const Text('伴侣或朋友，两端一样：都能定约定、都能发时间币'),
                onTap: () {
                  Get.back();
                  _showPeerTypeSheet(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.family_restroom),
                title: const Text('我陪 TA 坚持'),
                subtitle: const Text('我定规则、TA 执行，孩子或需要有人盯着的家人'),
                onTap: () {
                  Get.back();
                  _showFamilySheet(context);
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.key_outlined),
                title: const Text('我有邀请码'),
                subtitle: const Text('别人已经拉我进来，输入 6 位码'),
                onTap: () {
                  Get.back();
                  _showJoinDialog();
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  /// 二级：对等关系只选称谓，不改权限。
  void _showPeerTypeSheet(BuildContext context) {
    Get.bottomSheet(
      Material(
        color: Theme.of(context).cardColor,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text('和谁一起守约',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    SizedBox(height: 4),
                    Text('只是称呼不同，权利完全一样',
                        style: TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
                  ],
                ),
              ),
              ListTile(
                leading: const Icon(Icons.favorite_outline),
                title: const Text('伴侣'),
                subtitle: const Text('两个人互相提醒，不互相审判'),
                onTap: () {
                  Get.back();
                  _showBindDialog(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.people_outline),
                title: const Text('朋友'),
                subtitle: const Text('一起打卡，各自守自己的约'),
                onTap: () {
                  Get.back();
                  _showBindDialog(context, bondType: 'friend');
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  /// 二级：我陪 TA 坚持，这里才问设备归属。
  void _showFamilySheet(BuildContext context) {
    Get.bottomSheet(
      Material(
        color: Theme.of(context).cardColor,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text('TA 用哪台手机',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    SizedBox(height: 4),
                    Text('谁拿着手机，做法不一样',
                        style: TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
                  ],
                ),
              ),
              ListTile(
                leading: const Icon(Icons.phone_iphone),
                title: const Text('TA 用另一台手机'),
                subtitle: const Text('给孩子一台手机：生成 6 位码，TA 输入就能用'),
                onTap: () {
                  Get.back();
                  _showChildProfilePicker(context, thenDeviceCode: true);
                },
              ),
              ListTile(
                leading: const Icon(Icons.smartphone),
                title: const Text('TA 用我这台手机'),
                subtitle: const Text('在这台手机上切到小孩视图，随时能切回来'),
                onTap: () {
                  Get.back();
                  _showChildProfilePicker(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('TA 有自己的手机号'),
                subtitle: const Text('生成邀请码，由本人在自己手机上输入'),
                onTap: () {
                  Get.back();
                  _showInviteChildDialog();
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  /// 孩子没有自己的手机号时：选一个本机档案建立家庭关系。
  /// thenDeviceCode=true 时，建好关系后直接生成设备码给另一台手机用。
  Future<void> _showChildProfilePicker(BuildContext context,
      {bool thenDeviceCode = false}) async {
    final cc = Get.find<ChildController>();
    if (cc.children.isEmpty) {
      try {
        await cc.fetchChildren();
      } catch (_) {}
    }
    if (!mounted) return;
    if (cc.children.isEmpty) {
      final go = await Get.dialog<bool>(AlertDialog(
        title: const Text('还没有孩子档案'),
        content: const Text('孩子没有自己的手机号时，先在这台手机上建一个档案，约定就在这台手机上执行。'),
        actions: [
          TextButton(onPressed: () => Get.back(result: false), child: const Text('取消')),
          FilledButton(onPressed: () => Get.back(result: true), child: const Text('去建档')),
        ],
      ));
      if (go == true) Get.toNamed('/child/list');
      return;
    }
    final picked = await Get.dialog<Map<String, dynamic>>(AlertDialog(
      title: const Text('选择孩子'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: cc.children.map((e) {
          final child = Map<String, dynamic>.from(e as Map);
          return ListTile(
            leading: const Icon(Icons.child_care),
            title: Text('${child['name'] ?? '孩子'}'),
            subtitle: Text('${child['age'] ?? ''} 岁'),
            onTap: () => Get.back(result: child),
          );
        }).toList(),
      ),
      actions: [TextButton(onPressed: () => Get.back(), child: const Text('取消'))],
    ));
    if (picked == null || !mounted) return;
    final id = picked['id'] is int ? picked['id'] as int : int.parse('${picked['id']}');
    final ok = await c.bindChildProfile(id);
    if (!mounted) return;
    if (!ok) {
      Get.snackbar('失败', '网络异常或档案不存在',
          snackPosition: SnackPosition.BOTTOM);
      return;
    }
    if (thenDeviceCode) {
      await _showDeviceCode();
    } else {
      Get.snackbar('已建立', '家庭约定已建好，接下来设定约定了',
          snackPosition: SnackPosition.BOTTOM);
    }
  }

  /// 设备码：把它给孩子手机上输入，孩子不需要账号，家长也不用交出密码。
  Future<void> _showDeviceCode() async {
    final code = await c.createDeviceCode();
    if (code == null || code.isEmpty) {
      Get.snackbar('无法生成', '只有「TA 用另一台手机」的家庭关系可以生成设备码',
          snackPosition: SnackPosition.BOTTOM);
      return;
    }
    _showCodeDialog(
      '把这台手机交给孩子',
      code,
      '在孩子的手机上打开小成长星，输入上面这 6 位码。10 分钟内有效，只能用一次。',
    );
  }

  Future<void> _inviteGuardian() async {
    final code = await c.createGuardianInvite();
    if (code == null || code.isEmpty) {
      Get.snackbar('无法邀请', '这条家庭约定已经有两位家人，或你不是发起的一方',
          snackPosition: SnackPosition.BOTTOM);
      return;
    }
    _showCodeDialog('家人邀请码', code, '让对方在自己的账号里输入这个码，10 分钟内有效');
  }

  void _showCodeDialog(String title, String code, String hint) {
    Get.dialog(AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(hint, style: const TextStyle(fontSize: 13, color: AppTokens.textSecondary)),
          const SizedBox(height: 16),
          SelectableText(code,
              style: const TextStyle(fontSize: 30, letterSpacing: 8, fontWeight: FontWeight.w600)),
        ],
      ),
      actions: [TextButton(onPressed: () => Get.back(), child: const Text('知道了'))],
    ));
  }

  void _showInviteChildDialog() {
    final phoneCtrl = TextEditingController();
    Get.dialog(AlertDialog(
      title: const Text('邀请孩子账号'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
              '孩子用自己的手机号注册后，输入他的手机号生成邀请码。由孩子本人在自己手机上输入，关系才建立；绑定后该账号只属于这段家庭关系，不能再当家长。',
              style: TextStyle(fontSize: 13, color: AppTokens.textSecondary)),
          const SizedBox(height: 12),
          TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: '孩子的手机号', hintText: '11 位手机号')),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Get.back(), child: const Text('取消')),
        FilledButton(onPressed: () async {
          final code = await c.createChildInvite(phoneCtrl.text.trim());
          Get.back();
          if (code == null || code.isEmpty) {
            Get.snackbar('生成失败', '未找到该账号，请确认孩子已经注册',
                snackPosition: SnackPosition.BOTTOM);
            return;
          }
          _showCodeDialog('孩子账号邀请码', code, '让孩子在自己手机上输入这个码，10 分钟内有效');
        }, child: const Text('生成邀请码')),
      ],
    ));
  }

  void _showJoinDialog() {
    final codeCtrl = TextEditingController();
    Get.dialog(AlertDialog(
      title: const Text('输入邀请码'),
      content: TextField(
        controller: codeCtrl,
        textCapitalization: TextCapitalization.characters,
        decoration: const InputDecoration(labelText: '6 位邀请码', hintText: '例如 K7M2QP'),
      ),
      actions: [
        TextButton(onPressed: () => Get.back(), child: const Text('取消')),
        FilledButton(onPressed: () async {
          final code = codeCtrl.text.trim().toUpperCase();
          if (code.length != 6) {
            Get.snackbar('格式不对', '邀请码是 6 位字母或数字',
                snackPosition: SnackPosition.BOTTOM);
            return;
          }
          final err = await c.joinByCode(code);
          Get.back();
          Get.snackbar(err.isEmpty ? '成功' : '失败', err.isEmpty ? '已加入' : err,
              snackPosition: SnackPosition.BOTTOM);
        }, child: const Text('加入')),
      ],
    ));
  }

  void _showBindDialog(BuildContext context, {String bondType = 'couple'}) {
    final isCouple = bondType == 'couple';
    final phoneCtrl = TextEditingController();
    Get.dialog(AlertDialog(
      title: Text(isCouple ? '和伴侣一起' : '和朋友一起'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
              isCouple
                  ? '输入对方注册手机号，发出邀请。对方同意后，你们就能一起定约定、互相奖励时间'
                  : '输入对方注册手机号，发出邀请。对方同意后，就能一起打卡、互相提醒',
              style: const TextStyle(fontSize: 13, color: AppTokens.textSecondary)),
          const SizedBox(height: 12),
          TextField(controller: phoneCtrl, keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: '手机号', hintText: '11 位手机号')),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Get.back(), child: const Text('取消')),
        FilledButton(onPressed: () async {
          final ok = await c.bindByPhone(phoneCtrl.text.trim(), bondType: bondType);
          Get.back();
          Get.snackbar(ok ? '邀请已发出' : '没找到这个人',
              ok ? '对方在「一起自律」里同意后生效' : '请确认对方已经用这个手机号注册',
              snackPosition: SnackPosition.BOTTOM);
        }, child: const Text('发出邀请')),
      ],
    ));
  }

  void _showGrantDialog(BuildContext context) {
    final ctrl = TextEditingController(text: '30');
    Get.dialog(AlertDialog(
      title: const Text('奖励时间币'),
      content: TextField(controller: ctrl, keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: '分钟数', hintText: '例如 30')),
      actions: [
        TextButton(onPressed: () => Get.back(), child: const Text('取消')),
        FilledButton(onPressed: () async {
          final minutes = int.tryParse(ctrl.text.trim()) ?? 0;
          if (minutes <= 0) return;
          final ok = await c.grant(minutes);
          Get.back();
          Get.snackbar(ok ? '已发放' : '失败', ok ? '时间币已到账' : '发放失败',
              snackPosition: SnackPosition.BOTTOM);
        }, child: const Text('发放')),
      ],
    ));
  }

  void _showCommitmentDialog(BuildContext context) {
    final titleCtrl = TextEditingController(text: '晚间专注');
    final minutesCtrl = TextEditingController(text: '60');
    final executor = ExecutorService();
    final selectedPackages = <String>[];
    String? familySelection; // iOS 系统 picker 返回的 opaque token JSON
    bool shareLocation = false; // 位置共享是约定项，默认关

    Get.dialog(StatefulBuilder(builder: (dialogContext, setDialogState) {
      return AlertDialog(
        title: const Text('设定自律约定'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: '约定名称')),
              const SizedBox(height: 10),
              TextField(controller: minutesCtrl, keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '每日专注分钟数')),
              const SizedBox(height: 14),
              const Text('限制哪些应用', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              SizedBox(
                width: double.maxFinite,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.apps, size: 18),
                  label: Text(
                    !executor.supported
                        ? '当前平台不支持限制'
                        : familySelection != null
                            ? '已用系统选择器限制应用（iOS）'
                            : selectedPackages.isEmpty
                                ? '选择要限制的 App'
                                : '已选择 ${selectedPackages.length} 个 App',
                    style: const TextStyle(fontSize: 13),
                  ),
                  onPressed: !executor.supported
                      ? null
                      : () async {
                          if (executor.isIOS) {
                            final sel = await executor.requestAppSelection();
                            if (sel != null) setDialogState(() => familySelection = sel);
                          } else {
                            final picked = await _showAndroidAppPicker(selectedPackages);
                            if (picked != null) {
                              setDialogState(() {
                                selectedPackages
                                  ..clear()
                                  ..addAll(picked);
                              });
                            }
                          }
                        },
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: shareLocation,
                onChanged: (v) => setDialogState(() => shareLocation = v),
                title: const Text('这一期共享位置', style: TextStyle(fontSize: 13)),
                subtitle: const Text('默认关闭。开启后对方能看到你最后一次定位；关闭或到期都会通知对方并清除。',
                    style: TextStyle(fontSize: 11, color: AppTokens.textSecondary)),
              ),
              const SizedBox(height: 6),
              const Text('规则只在本机执行，由本人确认并授权；对方只看到是否履行。',
                  style: TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: const Text('取消')),
          FilledButton(onPressed: () async {
            final minutes = int.tryParse(minutesCtrl.text.trim()) ?? 60;
            final rules = <String, dynamic>{
              'daily_minutes': minutes,
              'blocked_categories': ['social', 'game', 'video'],
              'blocked_packages': selectedPackages,
            };
            if (familySelection != null) rules['family_selection'] = familySelection;
            final ok = await c.createCommitment(titleCtrl.text.trim(), rules,
                shareLocation: shareLocation);
            Get.back();
            Get.snackbar(ok ? '已设定' : '失败', ok ? '等待对方确认' : '设定失败',
                snackPosition: SnackPosition.BOTTOM);
          }, child: const Text('设定')),
        ],
      );
    }));
  }

  /// Android 应用多选：原生读取已安装应用，勾选结果写进 rules.blocked_packages。
  Future<List<String>?> _showAndroidAppPicker(List<String> initial) async {
    final apps = await ExecutorService().listInstalledApps();
    if (apps.isEmpty) {
      Get.snackbar('读取失败', '未获取应用列表，请确认已授予「使用情况访问」权限',
          snackPosition: SnackPosition.BOTTOM);
      return null;
    }
    final picked = <String>{...initial};
    return Get.dialog<List<String>>(
      AlertDialog(
        title: const Text('选择要限制的 App'),
        content: SizedBox(
          width: double.maxFinite,
          height: 420,
          child: StatefulBuilder(builder: (pickerContext, setPickerState) {
            return ListView.builder(
              itemCount: apps.length,
              itemBuilder: (context, i) {
                final app = apps[i];
                final pkg = (app['package'] ?? '').toString();
                return CheckboxListTile(
                  dense: true,
                  title: Text((app['name'] ?? pkg).toString()),
                  subtitle: Text(pkg, style: const TextStyle(fontSize: 10)),
                  value: picked.contains(pkg),
                  onChanged: (v) => setPickerState(() {
                    if (v == true) {
                      picked.add(pkg);
                    } else {
                      picked.remove(pkg);
                    }
                  }),
                );
              },
            );
          }),
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: const Text('取消')),
          FilledButton(
            onPressed: () => Get.back(result: picked.toList()),
            child: const Text('确定'),
          ),
        ],
      ),
      barrierDismissible: false,
    );
  }

  void _showRedeemDialog(BuildContext context) {
    final ctrl = TextEditingController(text: '30');
    Get.dialog(AlertDialog(
      title: const Text('申请兑换'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(controller: ctrl, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: '消耗时间币（分钟）')),
          const SizedBox(height: 10),
          const Text('申请后由对方确认并兑现。',
              style: TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Get.back(), child: const Text('取消')),
        FilledButton(onPressed: () async {
          final minutes = int.tryParse(ctrl.text.trim()) ?? 0;
          if (minutes <= 0) return;
          final ok = await c.redeem(minutes, 'virtual', {'type': 'entertainment'});
          Get.back();
          Get.snackbar(ok ? '已提交' : '失败', ok ? '等待对方确认' : '余额不足或网络异常',
              snackPosition: SnackPosition.BOTTOM);
        }, child: const Text('提交')),
      ],
    ));
  }

  // ---------- 一起自律：人 → 星 → 约定 ----------

  /// 一段关系里有哪些人。我、对方，家庭关系里还有孩子。
  List<Map<String, String>> _members() {
    final people = <Map<String, String>>[
      {'key': 'peer', 'name': c.peerName, 'role': '搭档'},
      {
        'key': 'me',
        'name': (Get.find<UserController>().user['nickname'] ?? '我').toString(),
        'role': '我',
      },
    ];
    final bond = c.currentBond['bond'];
    if (bond is Map && bond['bond_type'] == 'family') {
      for (final raw in Get.find<ChildController>().children) {
        final m = Map<String, dynamic>.from(raw as Map);
        people.add({
          'key': 'c${m['id']}',
          'name': (m['name'] ?? '孩子').toString(),
          'role': '孩子',
        });
      }
    }
    // 记住上次拖出来的顺序：人是有主次的，别每次进来都回到默认排法
    final saved = _readMemberOrder();
    if (saved.isNotEmpty) {
      people.sort((a, b) {
        final ia = saved.indexOf(a['key']!);
        final ib = saved.indexOf(b['key']!);
        return (ia < 0 ? 999 : ia).compareTo(ib < 0 ? 999 : ib);
      });
    }
    return people;
  }

  String get _orderKey => 'bond_member_order_${c.currentBondId}';

  List<String> _readMemberOrder() {
    try {
      final raw = Hive.box('settings_box').get(_orderKey);
      if (raw is List) return raw.map((e) => '$e').toList();
    } catch (_) {}
    return const [];
  }

  void _saveMemberOrder(List<String> keys) {
    try {
      Hive.box('settings_box').put(_orderKey, keys);
    } catch (_) {}
  }

  /// 成员条：一排头像，长按可以拖动换顺序。
  Widget _memberStrip() {
    final people = _members();
    return SizedBox(
      height: 88,
      child: ReorderableListView.builder(
        scrollDirection: Axis.horizontal,
        buildDefaultDragHandles: false,
        itemCount: people.length,
        onReorder: (oldIndex, newIndex) {
          if (newIndex > oldIndex) newIndex -= 1;
          final next = people.map((e) => e['key']!).toList();
          final moved = next.removeAt(oldIndex);
          next.insert(newIndex, moved);
          _saveMemberOrder(next);
          setState(() {});
        },
        itemBuilder: (context, i) {
          final p = people[i];
          final mine = p['key'] == 'me';
          final color = mine ? AppTokens.primary : const Color(0xFFEF5B6E);
          return ReorderableDelayedDragStartListener(
            key: ValueKey(p['key']),
            index: i,
            child: Container(
              width: 72,
              margin: const EdgeInsets.only(right: 8),
              child: Column(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color.withOpacity(0.14),
                      border: mine
                          ? Border.all(color: color.withOpacity(0.5), width: 2)
                          : null,
                    ),
                    child: Text(
                      (p['name'] ?? '?').characters.isEmpty
                          ? '?'
                          : (p['name']!).characters.first,
                      style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: color),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(p['name'] ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppTokens.textPrimary)),
                  Text(p['role'] ?? '',
                      style: const TextStyle(
                          fontSize: 10, color: AppTokens.textSecondary)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// 两个人各自的星星：TA 和我各攒一份，谁认真谁长星，不用比嘴。
  Widget _starRow() {
    final s = c.stars;
    final myStars = (s['my_stars'] is num)
        ? (s['my_stars'] as num).toDouble()
        : double.tryParse('${s['my_stars'] ?? 0}') ?? 0;
    final peerStars = (s['peer_stars'] is num)
        ? (s['peer_stars'] as num).toDouble()
        : double.tryParse('${s['peer_stars'] ?? 0}') ?? 0;
    final myName = (s['my_name'] ?? '我').toString();
    final peerName = (s['peer_name'] ?? c.peerName).toString();
    return Row(
      children: [
        Expanded(
          child: _starPill(
            name: peerName,
            stars: peerStars,
            color: const Color(0xFFEF5B6E),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _starPill(
            name: myName,
            stars: myStars,
            color: AppTokens.primary,
          ),
        ),
      ],
    );
  }

  Widget _starPill({required String name, required double stars, required Color color}) {
    final text = stars == stars.roundToDouble()
        ? '${stars.toInt()}'
        : stars.toStringAsFixed(1);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(color: Color(0x0F1B2559), blurRadius: 12, offset: Offset(0, 3)),
        ],
      ),
      child: Row(
        children: [
          Icon(Icons.star_rounded, size: 20, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12, color: AppTokens.textSecondary)),
          ),
          Text(text,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w800, color: color)),
        ],
      ),
    );
  }

  /// 旧的监督型约定（孩子设备管控）还在的，单独挂一块，不和新约定混在一起。
  bool get _hasSupervise => c.commitments.any((e) {
        final m = Map<String, dynamic>.from(e as Map);
        final mode = (m['mode'] ?? 'supervise').toString();
        return mode == 'supervise' &&
            m['status'] != 'ended' &&
            m['status'] != 'rejected';
      });

  /// 共同约定 = 两个人各做一半；我的约定 = 一个人也能算数。
  Widget _promiseSection(String mode) {
    final items = c.commitments
        .map((e) => Map<String, dynamic>.from(e as Map))
        .where((m) => (m['mode'] ?? 'supervise').toString() == mode)
        .where((m) => m['status'] != 'ended' && m['status'] != 'rejected')
        .toList();
    final joint = mode == 'joint';
    final pendingMe = items.where((m) => _needsMyAccept(m)).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(joint ? '共同约定' : '我的约定',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700)),
            if (pendingMe > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(99)),
                child: Text('$pendingMe 条待点头',
                    style: const TextStyle(fontSize: 10.5, color: Colors.orange)),
              ),
            ],
            const Spacer(),
            TextButton.icon(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 30),
              ),
              onPressed: () => _showPromiseDialog(joint ? 'joint' : 'solo'),
              icon: const Icon(Icons.add, size: 16),
              label: Text(joint ? '提交约定' : '定一件',
                  style: const TextStyle(fontSize: 12.5)),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          joint
              ? '两个人都做到了才都点亮；想解除要两个人都同意。'
              : '只关乎我自己，一个人定了就算，一个人做到就算。',
          style: const TextStyle(fontSize: 11.5, color: AppTokens.textSecondary),
        ),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(joint ? '还没有一起做的事。提一件，等对方点头。' : '还没有自己的约定。',
                style: const TextStyle(
                    fontSize: 12, color: AppTokens.textSecondary)),
          )
        else
          ...items.map(_promiseCard),
      ],
    );
  }

  bool _needsMyAccept(Map<String, dynamic> item) {
    final status = (item['status'] ?? 'pending').toString();
    if (status != 'pending' || item['accepted'] == true) return false;
    final creator = item['creator_id'];
    final peer = c.peerId;
    // 对方定的、还没点头的，才是「等我」
    return peer != null && creator != null && '${creator}' == '${peer}';
  }

  Widget _promiseCard(Map<String, dynamic> item) {
    final id = item['id'] is int ? item['id'] as int : int.tryParse('${item['id']}');
    final joint = (item['mode'] ?? 'solo').toString() == 'joint';
    final status = (item['status'] ?? 'pending').toString();
    final accepted = item['accepted'] == true;
    final myChecked = item['my_checked'] == true;
    final peerChecked = item['peer_checked'] == true;
    final endBy = item['end_requested_by'];
    final waitingMe = _needsMyAccept(item);

    String hint;
    if (status == 'pending' && !accepted) {
      hint = waitingMe ? '${c.peerName}想和你一起做，等你点头' : '等${c.peerName}点头';
    } else if (endBy != null && '${endBy}' == '${c.peerId}') {
      hint = '${c.peerName}想解除这条，等你决定';
    } else if (endBy != null) {
      hint = '你已经提了解除，等${c.peerName}点头';
    } else if (joint && peerChecked && myChecked) {
      hint = '今天都做到了';
    } else if (joint && peerChecked && !myChecked) {
      hint = '${c.peerName}已做到，等你';
    } else if (joint && myChecked && !peerChecked) {
      hint = '你已做到，等${c.peerName}';
    } else if (!joint && myChecked) {
      hint = '今天做到了';
    } else {
      hint = _periodText(item);
    }

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(color: Color(0x0F1B2559), blurRadius: 12, offset: Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                joint ? Icons.favorite_rounded : Icons.directions_run_rounded,
                size: 18,
                color: (myChecked && (!joint || peerChecked))
                    ? const Color(0xFFEF5B6E)
                    : AppTokens.textSecondary.withOpacity(0.6),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text((item['title'] ?? '约定').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w600)),
              ),
              if (id != null)
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 28),
                  ),
                  onPressed: () => _showPromiseSheet(item),
                  child: const Icon(Icons.more_horiz, size: 18),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(hint,
              style: const TextStyle(fontSize: 11.5, color: AppTokens.textSecondary)),
          const SizedBox(height: 10),
          if (status == 'pending' && !accepted)
            _promisePendingActions(item, id)
          else if (endBy != null)
            _promiseEndActions(item, id, endBy)
          else if (id != null)
            _heartRow(id: id, joint: joint, myChecked: myChecked, peerChecked: peerChecked),
        ],
      ),
    );
  }

  /// 两个人各半边心：我只点得亮我自己这半边。
  Widget _heartRow({
    required int id,
    required bool joint,
    required bool myChecked,
    required bool peerChecked,
  }) {
    return Row(
      children: [
        Expanded(
          child: _halfHeart(
            label: '我',
            on: myChecked,
            color: AppTokens.primary,
            onTap: () async {
              final ok = myChecked
                  ? await c.undoCheckIn(id)
                  : await c.checkIn(id);
              if (!ok && Get.context != null) {
                Get.snackbar('没记上', '网络不稳，稍后再点一次',
                    snackPosition: SnackPosition.BOTTOM);
              }
            },
          ),
        ),
        if (joint) ...[
          const SizedBox(width: 8),
          Expanded(
            child: _halfHeart(
              label: c.peerName,
              on: peerChecked,
              color: const Color(0xFFEF5B6E),
              onTap: null,
            ),
          ),
        ],
        const SizedBox(width: 8),
        if (myChecked && (!joint || peerChecked))
          const Text('都点亮了',
              style: TextStyle(fontSize: 11.5, color: AppTokens.success)),
      ],
    );
  }

  Widget _halfHeart({
    required String label,
    required bool on,
    required Color color,
    VoidCallback? onTap,
  }) {
    final child = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: on ? color.withOpacity(0.12) : const Color(0xFFF4F5F8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: on ? color.withOpacity(0.45) : const Color(0xFFE3E6EF)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(on ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              size: 16, color: on ? color : AppTokens.textSecondary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              on ? '$label 做到了' : '$label 还没',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                  color: on ? color : AppTokens.textSecondary),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return child;
    return GestureDetector(onTap: onTap, child: child);
  }

  /// 还没生效：一条约定只需要两种动作——点头，或者撤掉。
  Widget _promisePendingActions(Map<String, dynamic> item, int? id) {
    if (id == null) return const SizedBox.shrink();
    final waitingMe = _needsMyAccept(item);
    return Row(
      children: [
        if (waitingMe)
          Expanded(
            child: SizedBox(
              height: 38,
              child: FilledButton(
                onPressed: () async {
                  final ok = await c.accept(id);
                  if (Get.context != null) {
                    Get.snackbar(ok ? '已开始' : '确认失败',
                        ok ? '从今天起，每天各点亮半边' : '这条可能已被撤回',
                        snackPosition: SnackPosition.BOTTOM);
                  }
                },
                child: const Text('我同意', style: TextStyle(fontSize: 13)),
              ),
            ),
          )
        else
          Expanded(
            child: SizedBox(
              height: 38,
              child: OutlinedButton(
                onPressed: () async {
                  final ok = await c.endCommitment(id);
                  if (Get.context != null) {
                    Get.snackbar(ok ? '已撤回' : '没撤回',
                        ok ? '这条约定已经收回' : '稍后再试',
                        snackPosition: SnackPosition.BOTTOM);
                  }
                },
                child: const Text('撤回', style: TextStyle(fontSize: 13)),
              ),
            ),
          ),
      ],
    );
  }

  /// 解除要双方同意：对方提的我能点头，我提的我能收回。
  Widget _promiseEndActions(Map<String, dynamic> item, int? id, dynamic endBy) {
    if (id == null) return const SizedBox.shrink();
    final mine = '${endBy}' != '${c.peerId}';
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 38,
            child: OutlinedButton(
              onPressed: () async {
                final ok = mine ? await c.cancelEnd(id) : await c.requestEnd(id);
                if (Get.context != null) {
                  Get.snackbar(ok ? (mine ? '已收回' : '已同意解除') : '没成功',
                      ok ? '这条约定还在' : '稍后再试',
                      snackPosition: SnackPosition.BOTTOM);
                }
              },
              child: Text(mine ? '收回解除' : '同意解除',
                  style: const TextStyle(fontSize: 13)),
            ),
          ),
        ),
      ],
    );
  }

  String _periodText(Map<String, dynamic> item) {
    final round = item['round_no'] ?? 1;
    final endRaw = item['period_end']?.toString();
    if (endRaw == null || endRaw.isEmpty) return '第 $round 期';
    final end = DateTime.tryParse(endRaw);
    if (end == null) return '第 $round 期';
    final left = end.difference(DateTime.now()).inDays;
    return left < 0 ? '第 $round 期 · 已到期' : '第 $round 期 · 还剩 ${left + 1} 天';
  }

  /// 建一条约定：共同的要对方点头，我的自己说了就算。
  void _showPromiseDialog(String mode) {
    final joint = mode == 'joint';
    final titleCtrl = TextEditingController();
    int days = 7;
    Get.dialog(AlertDialog(
      title: Text(joint ? '提一件一起做的事' : '定一件自己的事'),
      content: StatefulBuilder(builder: (context, setState) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: titleCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: '做什么',
                hintText: joint ? '比如：晚上一起学习' : '比如：晚上跑步',
              ),
            ),
            const SizedBox(height: 10),
            const Text('跑多久', style: TextStyle(fontSize: 12.5)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final d in [7, 14, 30])
                  ChoiceChip(
                    label: Text('$d 天'),
                    selected: days == d,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => days = d),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              joint
                  ? '提完之后等对方点头；每天两个人各点亮半边，都做了才算一起做到。'
                  : '一个人就能定，每天点一下就算做到，还能攒星星。',
              style: const TextStyle(fontSize: 11.5, color: AppTokens.textSecondary),
            ),
          ],
        );
      }),
      actions: [
        TextButton(onPressed: () => Get.back(), child: const Text('取消')),
        FilledButton(
          onPressed: () async {
            final title = titleCtrl.text.trim();
            if (title.isEmpty) return;
            final ok = await c.createCommitment(title, const {},
                periodDays: days, mode: mode);
            Get.back();
            Get.snackbar(
                ok ? '已提交' : '没成功',
                ok
                    ? (joint ? '等对方点头就生效' : '从今天起，每天点一下')
                    : '稍后再试',
                snackPosition: SnackPosition.BOTTOM);
          },
          child: const Text('提交'),
        ),
      ],
    ));
  }

  /// 约定的细节都在这里：结算、续期、AI 自动发星、解除。
  void _showPromiseSheet(Map<String, dynamic> item) {
    final id = item['id'] is int ? item['id'] as int : int.tryParse('${item['id']}');
    final joint = (item['mode'] ?? 'solo').toString() == 'joint';
    final status = (item['status'] ?? '').toString();
    Get.bottomSheet(
      Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text((item['title'] ?? '约定').toString(),
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(_periodText(item),
                style: const TextStyle(
                    fontSize: 12, color: AppTokens.textSecondary)),
            const SizedBox(height: 14),
            if (id != null && status == 'active')
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_repeat_rounded),
                title: const Text('结算这一期', style: TextStyle(fontSize: 14)),
                subtitle: const Text('做到几天算几天，不会白干',
                    style: TextStyle(fontSize: 11.5)),
                onTap: () async {
                  Get.back();
                  final ok = await c.settle(id);
                  Get.snackbar(ok ? '已结算' : '结算失败',
                      ok ? '记录册里多了一页' : '网络异常，请重试',
                      snackPosition: SnackPosition.BOTTOM);
                },
              ),
            if (id != null && status == 'settled')
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.refresh_rounded),
                title: const Text('再来一期', style: TextStyle(fontSize: 14)),
                subtitle: const Text('内容照旧，需要重新点头',
                    style: TextStyle(fontSize: 11.5)),
                onTap: () async {
                  Get.back();
                  final ok = await c.renew(id);
                  Get.snackbar(ok ? '已开新一期' : '失败',
                      ok ? '内容照旧，等对方重新确认' : '网络异常，请重试',
                      snackPosition: SnackPosition.BOTTOM);
                },
              ),
            if (id != null && joint)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.link_off_rounded),
                title: const Text('提出解除', style: TextStyle(fontSize: 14)),
                subtitle: const Text('对方点头才会真的结束',
                    style: TextStyle(fontSize: 11.5)),
                onTap: () async {
                  Get.back();
                  final ok = await c.requestEnd(id);
                  Get.snackbar(ok ? '已提出' : '没成功',
                      ok ? '等对方点头' : '网络异常，请重试',
                      snackPosition: SnackPosition.BOTTOM);
                },
              ),
            if (id != null && !joint)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.delete_outline_rounded),
                title: const Text('结束这条', style: TextStyle(fontSize: 14)),
                onTap: () async {
                  Get.back();
                  final ok = await c.requestEnd(id);
                  Get.snackbar(ok ? '已结束' : '没成功',
                      ok ? '这条约定收起来了' : '网络异常，请重试',
                      snackPosition: SnackPosition.BOTTOM);
                },
              ),
          ],
        ),
      ),
    );
  }
}
