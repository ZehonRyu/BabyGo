import 'package:flutter/material.dart';
import 'package:babygo_front/widgets/app_back_button.dart';
import 'package:get/get.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/theme/app_theme.dart';

/// 统计：默认看我自己的近 7 天打卡。
/// 有孩子时上面会多出一排切换——统计是通用的，谁的数据都能看，
/// 但第一眼必须是自己，而不是先问「哪个孩子」。
class StatsView extends StatefulWidget {
  const StatsView({super.key});

  @override
  State<StatsView> createState() => _StatsViewState();
}

class _StatsViewState extends State<StatsView> {
  final ChildController _childController = Get.find();
  final ApiService _apiService = Get.find();
  List<String> _labels = [];
  List<int> _values = [];
  int _total = 0;
  bool _loading = true;
  int _index = 0;

  /// 第一个永远是自己，后面才是孩子。
  List<Map<String, dynamic>> get _subjects {
    final list = <Map<String, dynamic>>[
      {'name': '我', 'subject': const {'subject_type': 'user'}},
    ];
    for (final raw in _childController.children) {
      final child = Safe.mapOf(raw);
      final id = Safe.asInt(child['id'], 0);
      if (id <= 0) continue;
      list.add({
        'name': Safe.name(child),
        'subject': {'subject_type': 'child', 'subject_id': id},
      });
    }
    return list;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    if (_childController.children.isEmpty) {
      await _childController.fetchChildren();
    }
    final subjects = _subjects;
    if (_index >= subjects.length) _index = 0;
    final subject = subjects[_index]['subject'] as Map<String, dynamic>;
    try {
      final data = await _apiService.getWeekCheckStats(
        Safe.asInt(subject['subject_id'], 0),
        subject: subject,
      );
      if (!mounted) return;
      setState(() {
        _labels = List<String>.from((data['labels'] as List?) ?? []);
        _values = ((data['values'] as List?) ?? [])
            .map((e) => Safe.asInt(e))
            .toList();
        _total = Safe.asInt(data['total']);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      Get.snackbar('错误', '加载统计失败: $e', snackPosition: SnackPosition.BOTTOM);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subjects = _subjects;
    final name = Safe.str(subjects[_index]['name'], '我');
    return Scaffold(
      backgroundColor: AppTokens.softBg,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text(
          '统计',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        backgroundColor: AppTokens.softBg,
        foregroundColor: AppTokens.textPrimary,
        elevation: 0,
        centerTitle: true,
        actions: [
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                if (subjects.length > 1) ...[
                  _subjectChips(subjects),
                  const SizedBox(height: 14),
                ],
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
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
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '$name · 近 7 天',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppTokens.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '合计 $_total 次',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        height: 220,
                        child: _values.every((v) => v == 0)
                            ? const Center(
                                child: Text(
                                  '这 7 天还没有打卡',
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: AppTokens.textSecondary),
                                ),
                              )
                            : _chart(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _subjectChips(List<Map<String, dynamic>> subjects) {
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: subjects.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final selected = i == _index;
          return GestureDetector(
            onTap: () {
              if (i == _index) return;
              setState(() => _index = i);
              _load();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? AppTokens.primary : Colors.white,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: selected ? AppTokens.primary : const Color(0xFFE2E5EF),
                ),
              ),
              child: Text(
                Safe.str(subjects[i]['name'], '我'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? Colors.white : AppTokens.textSecondary,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _chart() {
    final maxValue = _values.fold<int>(0, (a, b) => a > b ? a : b);
    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: (maxValue + 2).toDouble(),
        barTouchData: BarTouchData(enabled: true),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                if (value != value.roundToDouble()) return const SizedBox.shrink();
                return Text(
                  value.toInt().toString(),
                  style: const TextStyle(
                      fontSize: 10, color: AppTokens.textSecondary),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (i < 0 || i >= _labels.length) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _labels[i],
                    style: const TextStyle(
                        fontSize: 12, color: AppTokens.textSecondary),
                  ),
                );
              },
            ),
          ),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (value) => const FlLine(
            color: Color(0xFFEDEFF5),
            strokeWidth: 1,
          ),
        ),
        barGroups: List.generate(_values.length, (i) {
          return BarChartGroupData(
            x: i,
            barRods: [
              BarChartRodData(
                toY: _values[i].toDouble(),
                color: AppTokens.primary,
                width: 18,
                borderRadius: BorderRadius.circular(6),
              ),
            ],
          );
        }),
      ),
    );
  }
}
