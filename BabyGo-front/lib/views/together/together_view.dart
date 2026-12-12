import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:babygo_front/controllers/bond_controller.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/services/coach_service.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/utils/safe.dart';

/// 「一起」：一眼看见身边有谁。
///
/// 三块，从上到下：搭档（可以有好几个）→ 孩子（最多三个）→ AI 教练。
/// 每一块都是「头像 + 名字 + 一句说明」，点谁就进谁的那一页——不再是一行行文字列表，
/// 因为在一段关系里，人比状态重要。
class TogetherView extends StatefulWidget {
  const TogetherView({super.key});

  @override
  State<TogetherView> createState() => _TogetherViewState();
}

class _TogetherViewState extends State<TogetherView> {
  final BondController _bond = Get.find();
  final ChildController _child = Get.find();
  final CoachService _coach = Get.find();
  List<dynamic> _personas = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await Future.wait([
      _bond.refreshBonds(),
      _child.fetchChildren(),
    ]);
    try {
      _personas = await _coach.personas();
    } catch (_) {
      _personas = const [];
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTokens.softBg,
      appBar: AppBar(
        title: const Text('一起',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        backgroundColor: AppTokens.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            _section(
              title: '搭档',
              subtitle: '伴侣、朋友，一个手机号就能一起守约',
              actionLabel: '加一个',
              onAction: () => _openPartnerSheet(),
              child: _partnerRow(),
            ),
            const SizedBox(height: 14),
            _section(
              title: '孩子',
              subtitle: '每个孩子一份档案和星星，最多三个位置',
              actionLabel: '建档',
              onAction: () => Get.toNamed('/child/list'),
              child: _childRow(),
            ),
            const SizedBox(height: 14),
            _coachCard(),
          ],
        ),
      ),
    );
  }

  Widget _section({
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onAction,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0F1B2559),
              blurRadius: 14,
              offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTokens.textPrimary)),
              const Spacer(),
              InkWell(
                onTap: onAction,
                borderRadius: BorderRadius.circular(99),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(actionLabel,
                          style: const TextStyle(
                              fontSize: 11.5, color: AppTokens.primary)),
                      const Icon(Icons.chevron_right_rounded,
                          size: 15, color: AppTokens.primary),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(subtitle,
              style: const TextStyle(
                  fontSize: 11.5, color: AppTokens.textSecondary)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _partnerRow() {
    final peers = _bond.bonds
        .where((raw) => Safe.str((raw as Map)['state']) != 'ended')
        .toList();
    return SizedBox(
      height: 84,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final raw in peers) ...[
            _personTile(
              name: Safe.str((raw as Map)['peer_name'], '对方'),
              detail: _phoneTail(Safe.str(raw['peer_phone'])),
              color: const Color(0xFFEF5B6E),
              icon: Safe.str(raw['bond']?['bond_type']) == 'family'
                  ? Icons.family_restroom_rounded
                  : Icons.favorite_rounded,
              badge: Safe.str(raw['state']) == 'pending' ? '待确认' : null,
              onTap: () {
                _bond.selectBond(Map<String, dynamic>.from(raw));
                Get.toNamed('/bond');
              },
            ),
            const SizedBox(width: 12),
          ],
          _addTile('找个人', () => _openPartnerSheet()),
        ],
      ),
    );
  }

  Widget _childRow() {
    final rows = _child.children;
    return SizedBox(
      height: 84,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final raw in rows.take(3)) ...[
            _personTile(
              name: Safe.str((raw as Map)['name'], '宝贝'),
              detail: '星星 ${Safe.asInt(raw['available_score'])}',
              color: AppTokens.kidPrimary,
              icon: Icons.child_care_rounded,
              onTap: () => Get.toNamed('/child/list'),
            ),
            const SizedBox(width: 12),
          ],
          if (rows.length < 3) _addTile('建档', () => Get.toNamed('/child/list')),
        ],
      ),
    );
  }

  Widget _coachCard() {
    final name = _personas.isEmpty
        ? '还没有教练'
        : Safe.str((_personas.first as Map)['name'], 'AI 教练');
    final goals = _personas.isEmpty
        ? 0
        : Safe.asInt((_personas.first as Map)['goal_count']);
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => Get.toNamed('/coach/diy'),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [
            BoxShadow(
                color: Color(0x0F1B2559),
                blurRadius: 14,
                offset: Offset(0, 4)),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF7B6BFF).withOpacity(0.14),
              ),
              child: const Icon(Icons.psychology_rounded,
                  size: 24, color: Color(0xFF7B6BFF)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppTokens.textPrimary)),
                  const SizedBox(height: 2),
                  Text(
                    _loading
                        ? '正在找你的教练…'
                        : (_personas.isEmpty
                            ? '点这里定制一个，它帮你说清想做什么'
                            : '已定 $goals 个目标 · 随时可以聊两句'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11.5, color: AppTokens.textSecondary),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                size: 20, color: AppTokens.textSecondary),
          ],
        ),
      ),
    );
  }

  Widget _personTile({
    required String name,
    required String detail,
    required Color color,
    required IconData icon,
    String? badge,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 68,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 50,
                  height: 50,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withOpacity(0.14),
                  ),
                  child: Text(
                    _initial(name),
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: color),
                  ),
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                        shape: BoxShape.circle, color: Colors.white),
                    child: Icon(icon, size: 12, color: color),
                  ),
                ),
                if (badge != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: -6,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                            color: Colors.orange,
                            borderRadius: BorderRadius.circular(99)),
                        child: Text(badge,
                            style: const TextStyle(
                                fontSize: 9, color: Colors.white)),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTokens.textPrimary)),
            const SizedBox(height: 1),
            Text(detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 10, color: AppTokens.textSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _addTile(String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 68,
        child: Column(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFE3E6EF), width: 1.5),
              ),
              child: const Icon(Icons.add_rounded,
                  size: 22, color: AppTokens.textSecondary),
            ),
            const SizedBox(height: 8),
            Text(label,
                style: const TextStyle(
                    fontSize: 12, color: AppTokens.textSecondary)),
          ],
        ),
      ),
    );
  }

  /// 头像上的字：两个字的直接写全（小明、小红），三个字以上取第一个字。
  String _initial(String name) {
    final chars = name.characters;
    if (chars.isEmpty) return '?';
    if (chars.length <= 2) return name;
    return chars.first;
  }

  /// 手机号只露后四位：这一页是给人认人的，不是通讯录。
  String _phoneTail(String phone) {
    if (phone.isEmpty) return '孩子';
    if (phone.length <= 4) return phone;
    return '尾号 ${phone.substring(phone.length - 4)}';
  }

  /// 「加一个」和「找不到搭档时」共用同一个入口，避免两套文案。
  void _openPartnerSheet() {
    Get.toNamed('/bond');
  }
}
