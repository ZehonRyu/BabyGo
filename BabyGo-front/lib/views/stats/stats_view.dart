import 'package:flutter/material.dart';
import 'package:babygo_front/widgets/app_back_button.dart';
import 'package:get/get.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/theme/app_theme.dart';

class StatsView extends StatefulWidget {
  @override
  _StatsViewState createState() => _StatsViewState();
}

class _StatsViewState extends State<StatsView> {
  final ChildController _childController = Get.find();
  final ApiService _apiService = Get.find();
  List<String> _labels = [];
  List<int> _values = [];
  int _total = 0;
  bool _loading = true;
  Map<String, dynamic>? _child;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final child = _childController.selectedChild.isNotEmpty
        ? Map<String, dynamic>.from(_childController.selectedChild)
        : (_childController.children.isNotEmpty
            ? Map<String, dynamic>.from(_childController.children.first)
            : null);
    if (child == null || child['id'] == null) {
      setState(() {
        _loading = false;
        _child = null;
      });
      return;
    }
    try {
      final data = await _apiService.getWeekCheckStats(Safe.asInt(child['id']));
      setState(() {
        _child = child;
        _labels = List<String>.from((data['labels'] as List?) ?? []);
        _values = ((data['values'] as List?) ?? [])
            .map((e) => Safe.asInt(e))
            .toList();
        _total = Safe.asInt(data['total']);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
      Get.snackbar('错误', '加载统计失败: $e', snackPosition: SnackPosition.BOTTOM);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('成长统计'),
        backgroundColor: AppTokens.primary,
        actions: [
          IconButton(icon: Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : _child == null
              ? Center(child: Text('请先添加儿童', style: TextStyle(color: Colors.grey)))
              : SingleChildScrollView(
                  padding: EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${Safe.str(_child!['name'], '宝贝')} · 近7天打卡',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 8),
                      Text('合计 $_total 次', style: TextStyle(color: Colors.grey[600])),
                      SizedBox(height: 24),
                      SizedBox(
                        height: 220,
                        child: _values.every((v) => v == 0)
                            ? Center(child: Text('暂无打卡数据', style: TextStyle(color: Colors.grey)))
                            : BarChart(
                                BarChartData(
                                  alignment: BarChartAlignment.spaceAround,
                                  maxY: (_values.fold<int>(0, (a, b) => a > b ? a : b) + 2).toDouble(),
                                  barTouchData: BarTouchData(enabled: true),
                                  titlesData: FlTitlesData(
                                    leftTitles: AxisTitles(
                                      sideTitles: SideTitles(showTitles: true, reservedSize: 28),
                                    ),
                                    bottomTitles: AxisTitles(
                                      sideTitles: SideTitles(
                                        showTitles: true,
                                        getTitlesWidget: (value, meta) {
                                          final i = value.toInt();
                                          if (i < 0 || i >= _labels.length) return SizedBox.shrink();
                                          return Padding(
                                            padding: EdgeInsets.only(top: 6),
                                            child: Text(_labels[i], style: TextStyle(fontSize: 12)),
                                          );
                                        },
                                      ),
                                    ),
                                    rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                    topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                  ),
                                  borderData: FlBorderData(show: false),
                                  gridData: FlGridData(show: true, drawVerticalLine: false),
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
                              ),
                      ),
                    ],
                  ),
                ),
    );
  }
}
