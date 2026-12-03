import 'package:flutter/material.dart';
import 'package:babygo_front/widgets/app_back_button.dart';
import 'package:get/get.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/widgets/app_text_field.dart';
import 'package:babygo_front/theme/app_theme.dart';

class HabitSettingView extends StatefulWidget {
  final Map<String, dynamic> child;
  HabitSettingView({required this.child});

  @override
  _HabitSettingViewState createState() => _HabitSettingViewState();
}

class _HabitSettingViewState extends State<HabitSettingView> {
  final ApiService _api = Get.find();
  bool _loading = true;
  bool _saving = false;

  final _types = const [
    {'type': 'homework', 'label': '作业专注'},
    {'type': 'snack', 'label': '零食记录'},
    {'type': 'mood', 'label': '情绪日记'},
    {'type': 'companion', 'label': '亲子陪伴'},
  ];

  Set<String> _enabled = {'homework', 'snack', 'mood', 'companion'};
  Map<String, int> _limits = {
    'homework': 3,
    'snack': 2,
    'mood': 5,
    'companion': 2,
  };
  int _dailyGoal = 3;
  bool _allowNote = true;
  bool _requireReview = false;
  final _encourageCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _encourageCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final childId = Safe.asInt(widget.child['id'], -1);
      if (childId < 0) {
        setState(() => _loading = false);
        Get.snackbar('错误', '儿童信息无效', snackPosition: SnackPosition.BOTTOM);
        return;
      }
      final data = await _api.getHabitSetting(childId);
      setState(() {
        _enabled = Set<String>.from(List.from(data['enabled_types'] ?? []));
        _limits = Map<String, int>.from(
          (data['daily_limits'] as Map? ?? {}).map(
            (k, v) => MapEntry(k.toString(), Safe.asInt(v, 3)),
          ),
        );
        _dailyGoal = Safe.asInt(data['daily_goal'], 3);
        _allowNote = Safe.asBool(data['allow_kid_note'], true);
        _requireReview = Safe.asBool(data['require_review'], false);
        _encourageCtrl.text = Safe.str(data['encouragement']);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
      Get.snackbar('错误', '加载习惯设置失败', snackPosition: SnackPosition.BOTTOM);
    }
  }

  Future<void> _save() async {
    if (_enabled.isEmpty) {
      Get.snackbar('提示', '至少开启一种打卡类型', snackPosition: SnackPosition.BOTTOM);
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.updateHabitSetting(Safe.asInt(widget.child['id']), {
        'enabled_types': _enabled.toList(),
        'daily_goal': _dailyGoal,
        'daily_limits': _limits,
        'encouragement': _encourageCtrl.text.trim(),
        'allow_kid_note': _allowNote,
        'require_review': _requireReview,
      });
      Get.snackbar('成功', '习惯规则已保存，孩子端会立即生效', snackPosition: SnackPosition.BOTTOM);
      Get.back();
    } catch (e) {
      Get.snackbar('错误', '保存失败: $e', snackPosition: SnackPosition.BOTTOM);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/child/list'),
        title: Text('${widget.child['name']} · 习惯设置'),
        backgroundColor: AppTokens.primary,
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text('保存', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.all(16),
              children: [
                _sectionTitle('给孩子的鼓励语', '打卡首页会显示，让孩子感到被关注'),
                AppTextField(
                  controller: _encourageCtrl,
                  label: '给孩子的鼓励语',
                  hint: '例如：作业做完记得告诉妈妈哦～',
                  maxLength: 200,
                  maxLines: 3,
                  helperText: '打卡首页会显示这句话',
                ),
                SizedBox(height: 16),
                _sectionTitle('每日打卡目标', '完成目标后儿童端会庆祝'),
                Row(
                  children: [
                    Expanded(child: Text('每天至少打卡 $_dailyGoal 次')),
                    IconButton(
                      onPressed: () => setState(() => _dailyGoal = (_dailyGoal - 1).clamp(1, 20)),
                      icon: Icon(Icons.remove_circle_outline),
                    ),
                    Text('$_dailyGoal', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    IconButton(
                      onPressed: () => setState(() => _dailyGoal = (_dailyGoal + 1).clamp(1, 20)),
                      icon: Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
                SizedBox(height: 16),
                _sectionTitle('开启的打卡类型', '关闭后孩子端不显示该入口'),
                ..._types.map((t) {
                  final type = t['type']!;
                  final on = _enabled.contains(type);
                  return SwitchListTile(
                    title: Text(t['label']!),
                    value: on,
                    activeColor: AppTokens.primary,
                    onChanged: (v) {
                      setState(() {
                        if (v) {
                          _enabled.add(type);
                        } else {
                          _enabled.remove(type);
                        }
                      });
                    },
                  );
                }),
                SizedBox(height: 8),
                _sectionTitle('每日次数上限', '防止重复刷星，也保护零食记录不过量'),
                ..._types.map((t) {
                  final type = t['type']!;
                  final limit = _limits[type] ?? 3;
                  return ListTile(
                    title: Text(t['label']!),
                    subtitle: Text('今日最多 $limit 次'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          onPressed: () => setState(() => _limits[type] = (limit - 1).clamp(1, 20)),
                          icon: Icon(Icons.remove),
                        ),
                        Text('$limit'),
                        IconButton(
                          onPressed: () => setState(() => _limits[type] = (limit + 1).clamp(1, 20)),
                          icon: Icon(Icons.add),
                        ),
                      ],
                    ),
                  );
                }),
                SwitchListTile(
                  title: Text('允许孩子填写备注'),
                  subtitle: Text('关闭后打卡更简单，适合低龄儿童'),
                  value: _allowNote,
                  activeColor: AppTokens.primary,
                  onChanged: (v) => setState(() => _allowNote = v),
                ),
                SwitchListTile(
                  title: Text('打卡需家长审核'),
                  subtitle: Text('开启后孩子打卡先进入待审，通过后才发星'),
                  value: _requireReview,
                  activeColor: AppTokens.primary,
                  onChanged: (v) => setState(() => _requireReview = v),
                ),
                SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTokens.primary,
                    minimumSize: Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(_saving ? '保存中...' : '保存规则'),
                ),
              ],
            ),
    );
  }

  Widget _sectionTitle(String title, String tip) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8, top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          SizedBox(height: 2),
          Text(tip, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
        ],
      ),
    );
  }
}
