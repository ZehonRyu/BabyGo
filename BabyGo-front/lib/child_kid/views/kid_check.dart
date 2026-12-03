import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/controllers/task_controller.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/utils/date_util.dart';
import 'package:babygo_front/widgets/app_text_field.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/kid_decor.dart';
import 'package:babygo_front/widgets/app_form_sheet.dart';

class KidCheckView extends StatefulWidget {
  @override
  _KidCheckViewState createState() => _KidCheckViewState();
}

class _KidCheckViewState extends State<KidCheckView> {
  final ChildController _childController = Get.find();
  final TaskController _taskController = Get.find();
  final ApiService _apiService = Get.find();
  final TextEditingController _contentController = TextEditingController();
  late Worker _childListener;
  late Worker _childrenListener;
  Map<String, dynamic>? _todayPlan;
  List<Map<String, dynamic>> _visibleTypes = [];

  bool _loadingRecords = false;
  bool _loadingPlan = false;

  @override
  void initState() {
    super.initState();
    // 仅在选中儿童 id 变化时刷新，避免打卡后积分同步触发重复加载
    _childListener = ever(_childController.selectedChild, (child) {
      if (child is! Map || child['id'] == null) return;
      _loadCheckRecords();
      _loadPlan();
    });
    _childrenListener = ever(_childController.children, (_) {
      if (_taskController.checkRecords.isEmpty) {
        _loadCheckRecords();
      }
    });
    _loadCheckRecords();
    _loadPlan();
  }

  Future<void> _loadPlan() async {
    final child = _resolveChild();
    if (child == null || child['id'] == null || _loadingPlan) return;
    _loadingPlan = true;
    try {
      final plan = await _apiService.getTodayPlan(child['id']);
      if (!mounted) return;
      final enabled = List<String>.from(plan['habit']?['enabled_types'] ?? []);
      setState(() {
        _todayPlan = plan;
        _visibleTypes =
            _allCheckTypes.where((t) => enabled.contains(t['type'])).toList();
        if (_visibleTypes.isEmpty) _visibleTypes = List.from(_allCheckTypes);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _visibleTypes = List.from(_allCheckTypes));
    } finally {
      _loadingPlan = false;
    }
  }

  Map<String, dynamic>? _resolveChild() {
    if (_childController.selectedChild.isNotEmpty &&
        _childController.selectedChild['id'] != null) {
      return Map<String, dynamic>.from(_childController.selectedChild);
    }
    if (_childController.children.isNotEmpty) {
      // 不要在 ever 回调链路里副作用 selectChild，否则会和 clear/赋值形成死循环
      return Map<String, dynamic>.from(_childController.children.first);
    }
    return null;
  }

  Future<void> _loadCheckRecords() async {
    if (_loadingRecords) return;
    _loadingRecords = true;
    try {
      var child = _resolveChild();
      if (child == null) {
        // 进页时 selectedChild / children 可能尚未就绪，先拉儿童列表再试
        try {
          await _childController.fetchChildren();
        } catch (e) {
          print('Fetch children before check records error: $e');
        }
        child = _resolveChild();
      }

      if (child == null || child['id'] == null) {
        print(
          'Child is null or has no id. selectedChild: ${_childController.selectedChild}, '
          'children: ${_childController.children.length}',
        );
        return;
      }

      try {
        await _taskController.fetchCheckRecords(child['id']);
      } catch (e) {
        print('Error loading check records: $e');
        Get.snackbar('错误', '加载打卡记录失败: $e', snackPosition: SnackPosition.BOTTOM);
      }
    } finally {
      _loadingRecords = false;
    }
  }

  @override
  void dispose() {
    _contentController.dispose();
    _childListener.dispose();
    _childrenListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KidPageScaffold(
      title: '日常打卡',
      color: AppTokens.primary,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _buildCheckTypes(),
            const SizedBox(height: 20),
            _buildRecentRecords(),
          ],
        ),
      ),
    );
  }

  Widget _buildCheckTypes() {
    return GridView.builder(
      shrinkWrap: true,
      physics: NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 1.15,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount:
          (_visibleTypes.isEmpty ? _allCheckTypes : _visibleTypes).length,
      itemBuilder: (context, index) {
        final types = _visibleTypes.isEmpty ? _allCheckTypes : _visibleTypes;
        final type = types[index];
        Map planItem = {};
        final items = _todayPlan?['items'];
        if (items is List) {
          for (final e in items) {
            if (e is Map && e['check_type'] == type['type']) {
              planItem = e;
              break;
            }
          }
        }
        final remaining = planItem['remaining'];
        return Card(
          elevation: 4,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: InkWell(
            onTap: () => _showCheckDialog(context, type),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: type['color'],
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                        child:
                            Icon(type['icon'], size: 22, color: Colors.white)),
                  ),
                  SizedBox(height: 8),
                  Text(
                    type['label'],
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: 2),
                  Text(
                    remaining == null
                        ? type['desc']
                        : (remaining <= 0 ? '今日已满' : '还可打$remaining次'),
                    style: TextStyle(
                      fontSize: 11,
                      color: remaining == 0 ? Colors.orange : Colors.grey[500],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildRecentRecords() {
    return Column(
      children: [
        Row(
          children: [
            Icon(Icons.history, color: AppTokens.primary),
            SizedBox(width: 8),
            Text('最近打卡',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
        SizedBox(height: 16),
        Obx(() {
          if (_taskController.checkRecords.isEmpty) {
            return Center(
              child: Column(
                children: [
                  Icon(Icons.check_circle_outline,
                      size: 48, color: Colors.grey[300]),
                  SizedBox(height: 16),
                  Text('还没有打卡记录', style: TextStyle(color: Colors.grey[500])),
                ],
              ),
            );
          }
          return ListView.builder(
            shrinkWrap: true,
            physics: NeverScrollableScrollPhysics(),
            itemCount: _taskController.checkRecords.length,
            itemBuilder: (context, index) {
              final record = _taskController.checkRecords[index];
              return Card(
                margin: EdgeInsets.symmetric(vertical: 5),
                child: ListTile(
                  leading: Icon(
                    _getCheckIcon(record['check_type']),
                    color: _getCheckColor(record['check_type']),
                  ),
                  title: Text(_getCheckTypeName(record['check_type'])),
                  subtitle: Text(DateUtil.formatDateTime(record['check_time'])),
                  trailing: ((record['score_change'] is num) &&
                          (record['score_change'] as num) > 0)
                      ? Text('+${record['score_change']}星',
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.green))
                      : SizedBox.shrink(),
                ),
              );
            },
          );
        }),
      ],
    );
  }

  void _showCheckDialog(BuildContext context, Map<String, dynamic> type) {
    _contentController.clear();
    final child = _resolveChild();

    if (child == null) {
      Get.snackbar('提示', '请先添加儿童', snackPosition: SnackPosition.BOTTOM);
      return;
    }

    final allowNote = _todayPlan?['habit']?['allow_kid_note'] != false;
    String? mood;

    showAppFormSheet(
      context: context,
      title: '${type['label']}',
      subtitle: type['type'] == 'mood' ? '记录一下现在的心情吧' : '做完啦？点下面按钮打卡',
      icon: type['type'] == 'mood'
          ? Icons.emoji_emotions_rounded
          : Icons.verified_rounded,
      kidStyle: true,
      accent: AppTokens.kidPrimary,
      submitText: '完成打卡',
      children: [
        if (type['type'] == 'mood')
          StatefulBuilder(
            builder: (ctx, setLocal) {
              const moods = [
                {'k': '开心', 'e': '😄'},
                {'k': '平静', 'e': '😐'},
                {'k': '委屈', 'e': '😢'},
                {'k': '生气', 'e': '😠'},
              ];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '现在心情怎么样？',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: moods.map((m) {
                      final selected = mood == m['k'];
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                              right: m == moods.last ? 0 : 8),
                          child: GestureDetector(
                            onTap: () => setLocal(() => mood = m['k']),
                            child: AnimatedContainer(
                              duration: AppTokens.durationFast,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppTokens.kidPrimary.withOpacity(0.16)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: selected
                                      ? AppTokens.kidPrimary
                                      : const Color(0xFFEDE6D6),
                                  width: selected ? 2 : 1.2,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Text(m['e']!,
                                      style: const TextStyle(fontSize: 26)),
                                  const SizedBox(height: 4),
                                  Text(
                                    m['k']!,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: selected
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                      color: selected
                                          ? AppTokens.kidPrimaryDark
                                          : AppTokens.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              );
            },
          ),
        if (allowNote)
          AppTextField(
            controller: _contentController,
            kidStyle: true,
            label: type['type'] == 'mood' ? '想说的话（选填）' : '说说你做了什么',
            hint: '可以简单写两句～',
            maxLines: 3,
            maxLength: 100,
            textInputAction: TextInputAction.done,
          )
        else
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTokens.kidPrimary.withOpacity(0.08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Row(
              children: [
                Icon(Icons.touch_app_rounded,
                    size: 20, color: AppTokens.kidPrimary),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '这次不用写字，直接点「完成打卡」就好啦～',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AppTokens.kidPrimaryDark,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
      onSubmit: () async {
        if (type['type'] == 'mood' && (mood == null || mood!.isEmpty)) {
          Get.snackbar('还没选心情', '先选一个表情吧～',
              snackPosition: SnackPosition.BOTTOM);
          return false;
        }
        final content = type['type'] == 'mood'
            ? '心情：$mood${_contentController.text.trim().isEmpty ? '' : ' · ${_contentController.text.trim()}'}'
            : _contentController.text.trim();
        final ok = await _taskController.createCheckRecord({
          'child_id': child['id'],
          'check_type': type['type'],
          'content': content,
        });
        await _loadPlan();
        if (ok && (_todayPlan?['goal_reached'] == true)) {
          Get.snackbar('太棒了', '今日打卡目标完成！继续保持～',
              snackPosition: SnackPosition.BOTTOM);
        } else if (ok) {
          Get.snackbar('打卡成功', '又前进了一小步，真棒！',
              snackPosition: SnackPosition.BOTTOM);
        }
        return ok;
      },
    );
  }

  final List<Map<String, dynamic>> _allCheckTypes = [
    {
      'type': 'homework',
      'label': '作业专注',
      'desc': '认真完成作业',
      'icon': Icons.book,
      'color': AppTokens.primary
    },
    {
      'type': 'snack',
      'label': '零食记录',
      'desc': '记录健康零食',
      'icon': Icons.fastfood,
      'color': Color(0xFFf5576c)
    },
    {
      'type': 'mood',
      'label': '情绪日记',
      'desc': '记录今日心情',
      'icon': Icons.sentiment_satisfied,
      'color': Color(0xFF4facfe)
    },
    {
      'type': 'companion',
      'label': '亲子陪伴',
      'desc': '和爸爸妈妈一起',
      'icon': Icons.family_restroom,
      'color': Color(0xFF43e97b)
    },
  ];

  IconData _getCheckIcon(String type) {
    switch (type) {
      case 'homework':
        return Icons.book;
      case 'snack':
        return Icons.fastfood;
      case 'mood':
        return Icons.sentiment_satisfied;
      case 'companion':
        return Icons.family_restroom;
      default:
        return Icons.check_circle;
    }
  }

  Color _getCheckColor(String type) {
    switch (type) {
      case 'homework':
        return AppTokens.primary;
      case 'snack':
        return Color(0xFFf5576c);
      case 'mood':
        return Color(0xFF4facfe);
      case 'companion':
        return Color(0xFF43e97b);
      default:
        return Colors.grey;
    }
  }

  String _getCheckTypeName(String type) {
    switch (type) {
      case 'homework':
        return '作业专注';
      case 'snack':
        return '零食记录';
      case 'mood':
        return '情绪日记';
      case 'companion':
        return '亲子陪伴';
      default:
        return type;
    }
  }
}
