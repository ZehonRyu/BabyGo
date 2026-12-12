import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/utils/safe.dart';

/// 专注详情：主页看板点进来的地方。
/// 只回答三件事——今天坐住了多久、最近一周什么节奏、每一轮什么时候开始的。
class FocusDetailView extends StatefulWidget {
  const FocusDetailView({super.key});

  @override
  State<FocusDetailView> createState() => _FocusDetailViewState();
}

class _FocusDetailViewState extends State<FocusDetailView> {
  final ApiService _api = Get.find();
  Map<String, dynamic> _data = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await _api.getTomatoSummary(days: 7);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _days {
    final raw = _data['days'];
    if (raw is! List) return [];
    return raw.map((e) => Safe.mapOf(e)).toList();
  }

  List<Map<String, dynamic>> get _recent {
    final raw = _data['recent'];
    if (raw is! List) return [];
    return raw.map((e) => Safe.mapOf(e)).toList();
  }

  String get _todayKey {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTokens.softBg,
      appBar: AppBar(
        title: const Text(
          '专注记录',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        backgroundColor: AppTokens.softBg,
        foregroundColor: AppTokens.textPrimary,
        elevation: 0,
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              color: AppTokens.primary,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  _todayCard(),
                  const SizedBox(height: 16),
                  _weekCard(),
                  const SizedBox(height: 20),
                  _sectionTitle('每一轮'),
                  const SizedBox(height: 10),
                  _recentList(),
                ],
              ),
            ),
    );
  }

  Widget _todayCard() {
    final todayMinutes = Safe.asInt(_data['today_minutes']);
    final todayCount = Safe.asInt(_data['today_count']);
    final streak = Safe.asInt(_data['streak']);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTokens.primary, Color(0xFF7B6BFF)],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppTokens.primary.withOpacity(0.24),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '今天专注',
            style: TextStyle(fontSize: 13, color: Colors.white70),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$todayMinutes',
                style: const TextStyle(
                  fontSize: 44,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 6, bottom: 6),
                child: Text(
                  '分钟',
                  style: TextStyle(fontSize: 14, color: Colors.white70),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(height: 1, color: Colors.white.withOpacity(0.16)),
          const SizedBox(height: 12),
          Row(
            children: [
              _stat('$todayCount 个', '今天完成'),
              const SizedBox(width: 28),
              _stat('$streak 天', '连续专注'),
              const SizedBox(width: 28),
              _stat('${Safe.asInt(_data['total_minutes'])} 分钟', '近 7 天'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(String value, String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 3),
        Text(label,
            style: const TextStyle(fontSize: 11, color: Colors.white60)),
      ],
    );
  }

  Widget _weekCard() {
    final days = _days;
    final best = Safe.asInt(_data['best_minutes']);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F1B2559),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '最近 7 天',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: AppTokens.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 108,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: days.map((day) {
                final minutes = Safe.asInt(day['minutes']);
                final ratio = best <= 0 ? 0.0 : minutes / best;
                final isToday = Safe.str(day['date']) == _todayKey;
                final height = minutes <= 0 ? 4.0 : 12 + ratio * 56;
                return Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        minutes <= 0 ? '' : '$minutes',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: isToday
                              ? AppTokens.primary
                              : AppTokens.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 18,
                        height: height,
                        decoration: BoxDecoration(
                          color: isToday
                              ? AppTokens.primary
                              : AppTokens.primary.withOpacity(
                                  minutes <= 0 ? 0.10 : 0.28),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        Safe.str(day['label']).replaceFirst('周', ''),
                        style: TextStyle(
                          fontSize: 11,
                          color: isToday
                              ? AppTokens.primary
                              : AppTokens.textSecondary,
                          fontWeight:
                              isToday ? FontWeight.w700 : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppTokens.textPrimary,
        ),
      ),
    );
  }

  Widget _recentList() {
    if (_recent.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 32),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Center(
          child: Text(
            '还没有专注记录，去坐第一轮吧',
            style: TextStyle(fontSize: 13, color: AppTokens.textSecondary),
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F1B2559),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          for (var i = 0; i < _recent.length; i++) ...[
            _recentRow(_recent[i]),
            if (i != _recent.length - 1)
              const Divider(height: 1, indent: 16, endIndent: 16),
          ],
        ],
      ),
    );
  }

  Widget _recentRow(Map<String, dynamic> record) {
    final minutes = Safe.asInt(record['minutes']);
    final status = Safe.asInt(record['status']);
    final start = DateTime.tryParse(Safe.str(record['start_time']));
    final done = status == 2;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: (done ? AppTokens.primary : AppTokens.textSecondary)
                  .withOpacity(0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              done ? Icons.check_rounded : Icons.remove_rounded,
              size: 20,
              color: done ? AppTokens.primary : AppTokens.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  start == null ? '—' : _dayLabel(start),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _statusLabel(status),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '$minutes 分钟',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTokens.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  String _dayLabel(DateTime time) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(time.year, time.month, time.day);
    final diff = today.difference(day).inDays;
    final hm =
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    if (diff == 0) return '今天 $hm';
    if (diff == 1) return '昨天 $hm';
    return '${time.month}月${time.day}日 $hm';
  }

  String _statusLabel(int status) {
    switch (status) {
      case 1:
        return '进行中';
      case 2:
        return '完整走完一轮';
      case 4:
        return '中途结束了';
      default:
        return '已结束';
    }
  }
}
