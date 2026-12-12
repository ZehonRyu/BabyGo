import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/bond_controller.dart';
import 'package:babygo_front/services/bond_service.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/utils/bond_labels.dart';

/// 记录册：一条关系一本，一期一页。
///
/// 设计约束只有一条——**以自动生成为主，手动只补一句**。
/// 让用户写日记，没人写；一期结束自动排成一页，什么都不补也成立。
/// 账可以清，一起做过的事值得留着，所以关系结束后这页只读、仍能翻。
class JournalView extends StatefulWidget {
  const JournalView({super.key});

  @override
  State<JournalView> createState() => _JournalViewState();
}

class _JournalViewState extends State<JournalView> {
  final BondController c = Get.find();
  final BondService _service = Get.find();
  List<dynamic> _pages = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final pages = await c.journal();
    if (!mounted) return;
    setState(() {
      _pages = pages;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTokens.softBg,
      appBar: AppBar(
        title: Text('${bondRelationLabel(
          c.currentBond['bond']?['bond_type']?.toString(),
          c.currentBond['role']?.toString(),
          c.peerName,
        )} · 记录册'),
        backgroundColor: AppTokens.primary,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _pages.isEmpty ? _empty() : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                itemCount: _pages.length,
                itemBuilder: (context, i) =>
                    _page(Map<String, dynamic>.from(_pages[i] as Map), i == 0),
              ),
            ),
    );
  }

  Widget _empty() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(40),
      children: [
        const SizedBox(height: 60),
        Icon(Icons.auto_stories_outlined, size: 64, color: Colors.grey.shade400),
        const SizedBox(height: 16),
        Text('还没有翻过的一页',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 17, color: Colors.grey.shade700)),
        const SizedBox(height: 8),
        Text('一期结束后会自动生成一页：达成情况、照片、说过的话，都在里面。',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade500, height: 1.6)),
      ],
    );
  }

  Widget _page(Map<String, dynamic> page, bool latest) {
    Map<String, dynamic> summary = {};
    try {
      summary = Map<String, dynamic>.from(
          jsonDecode((page['summary_json'] ?? '{}').toString()));
    } catch (_) {}
    final photos = (summary['photos'] as List?) ?? const [];
    final notes = (summary['notes'] as List?) ?? const [];
    final total = page['total_days'] ?? 0;
    final ward = page['ward_days'] ?? 0;
    final owner = page['owner_days'] ?? 0;
    final passed = page['passed'] == true;
    final start = '${page['period_start'] ?? ''}'.replaceFirst('T', ' ').split('.').first;
    final end = '${page['period_end'] ?? ''}'.replaceFirst('T', ' ').split('.').first;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        boxShadow: const [
          BoxShadow(color: Color(0x0F1B2559), blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTokens.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text('第 ${page['round_no'] ?? 1} 期',
                      style: const TextStyle(fontSize: 11, color: AppTokens.primary)),
                ),
                const SizedBox(width: 8),
                if (latest)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTokens.accent.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: const Text('最近',
                        style: TextStyle(fontSize: 11, color: AppTokens.accent)),
                  ),
                const Spacer(),
                Text('$total 天', style: const TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
              ],
            ),
            const SizedBox(height: 10),
            Text('${page['title'] ?? '这一期'}',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('$start — $end',
                style: const TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
            const SizedBox(height: 14),
            Row(
              children: [
                _stat('我这边', '$owner 天'),
                const SizedBox(width: 22),
                _stat('对方', '$ward 天'),
                const Spacer(),
                if (passed)
                  Row(children: const [
                    Icon(Icons.verified_rounded, size: 16, color: AppTokens.success),
                    SizedBox(width: 4),
                    Text('双方都没缺',
                        style: TextStyle(fontSize: 12, color: AppTokens.success)),
                  ]),
              ],
            ),
            if (photos.isNotEmpty) ...[
              const SizedBox(height: 14),
              SizedBox(
                height: 92,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: photos.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, i) => ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network('${photos[i]}',
                        width: 92, height: 92, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                              width: 92,
                              height: 92,
                              color: const Color(0xFFF1F3FF),
                              child: const Icon(Icons.image_not_supported_outlined,
                                  size: 20, color: Color(0xFFB9BECB)),
                            )),
                  ),
                ),
              ),
            ],
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 12),
              ...notes.take(2).map((n) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('“$n”',
                        style: TextStyle(
                            fontSize: 12.5, color: Colors.grey.shade600, height: 1.5)),
                  )),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFAFBFF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      (page['note'] as String?)?.isNotEmpty == true
                          ? '“${page['note']}”'
                          : '写一句话留在这页上（不写也成立）',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: (page['note'] as String?)?.isNotEmpty == true
                            ? AppTokens.textPrimary
                            : AppTokens.textSecondary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: () => _editNote(page),
                  ),
                ],
              ),
            ),
            if ((page['credit_minutes'] ?? 0) > 0) ...[
              const SizedBox(height: 10),
              Text('这期结算了 ${page['credit_minutes']} 分钟时间币',
                  style: const TextStyle(fontSize: 11.5, color: AppTokens.textSecondary)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 11, color: AppTokens.textSecondary)),
      ],
    );
  }

  Future<void> _editNote(Map<String, dynamic> page) async {
    final ctrl = TextEditingController(text: (page['note'] ?? '').toString());
    final text = await Get.dialog<String>(AlertDialog(
      title: const Text('留一句话'),
      content: TextField(
        controller: ctrl,
        maxLength: 60,
        autofocus: true,
        decoration: const InputDecoration(hintText: '比如「这周最难的是周三」'),
      ),
      actions: [
        TextButton(onPressed: () => Get.back(), child: const Text('取消')),
        FilledButton(onPressed: () => Get.back(result: ctrl.text.trim()), child: const Text('存下')),
      ],
    ));
    if (text == null) return;
    final id = page['id'] is int ? page['id'] as int : int.parse('${page['id']}');
    try {
      await _service.journalNote(id, text);
      await _load();
    } catch (_) {
      Get.snackbar('存不下', '关系结束后这一页只能看，不能再加',
          snackPosition: SnackPosition.BOTTOM);
    }
  }
}
