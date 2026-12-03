import 'package:flutter/material.dart';
import 'package:babygo_front/widgets/app_back_button.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/views/child/habit_setting_view.dart';
import 'package:babygo_front/utils/safe.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/app_text_field.dart';
import 'package:babygo_front/widgets/app_form_sheet.dart';

/// 儿童档案：家长端列表 + 移动端友好的新增/编辑表单。
class ChildListView extends StatelessWidget {
  final ChildController _childController = Get.find();

  static const _avatarColors = [
    Color(0xFF6C8CFF),
    Color(0xFFFF9F6B),
    Color(0xFF59C7A8),
    Color(0xFFB98CFF),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('儿童档案',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        backgroundColor: AppTokens.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: '添加儿童',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _openChildForm(context),
          ),
        ],
      ),
      body: Obx(() {
        if (_childController.isLoading.value) {
          return const Center(child: CircularProgressIndicator());
        }
        if (_childController.children.isEmpty) {
          return _emptyState(context);
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          itemCount: _childController.children.length,
          itemBuilder: (context, index) {
            final child = Safe.mapOf(_childController.children[index]);
            final color = _avatarColors[index % _avatarColors.length];
            final ageText = Safe.ageLabel(child['age']);
            final score = Safe.asDouble(child['available_score']);
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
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
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
                child: Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          Safe.initial(child),
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: color,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  Safe.name(child),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppTokens.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _tag('$ageText${_genderText(child['gender'])}'),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.star_rounded,
                                  size: 16, color: AppTokens.star),
                              const SizedBox(width: 4),
                              Text(
                                '可用 ${score.toStringAsFixed(0)} 星',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppTokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '习惯设置',
                      icon: const Icon(Icons.tune_rounded, size: 21),
                      color: AppTokens.primary,
                      onPressed: () => Get.to(() => HabitSettingView(child: child)),
                    ),
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert_rounded,
                          size: 20, color: AppTokens.textSecondary),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      onSelected: (v) {
                        if (v == 'edit') {
                          _openChildForm(context, child: child);
                        } else if (v == 'delete') {
                          _deleteChild(context, child);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'edit',
                          child: Row(
                            children: [
                              Icon(Icons.edit_outlined, size: 18),
                              SizedBox(width: 10),
                              Text('编辑资料'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline,
                                  size: 18, color: AppTokens.danger),
                              SizedBox(width: 10),
                              Text('删除档案',
                                  style: TextStyle(color: AppTokens.danger)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      }),
    );
  }

  Widget _emptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: AppTokens.primary.withOpacity(0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.child_care_rounded,
                size: 46, color: AppTokens.primary),
          ),
          const SizedBox(height: 18),
          const Text(
            '还没有添加儿童',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppTokens.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '添加档案后就可以开始记录成长了',
            style: TextStyle(fontSize: 13.5, color: AppTokens.textSecondary),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: 190,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: () => _openChildForm(context),
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('添加儿童'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTokens.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F4FB),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 11.5, color: AppTokens.textSecondary),
      ),
    );
  }

  String _genderText(dynamic g) {
    if (g == 'male') return ' · 男孩';
    if (g == 'female') return ' · 女孩';
    if (g == 'other') return ' · 宝贝';
    return '';
  }

  /// 新增 / 编辑共用一个底部表单，字段在手机上垂直排布、空间充足。
  void _openChildForm(BuildContext context, {Map<String, dynamic>? child}) {
    final isEdit = child != null;
    final nameController = TextEditingController(text: isEdit ? Safe.name(child, '') : '');
    final ageController = TextEditingController(
      text: isEdit && child['age'] != null ? Safe.asInt(child['age']).toString() : '',
    );
    String gender = isEdit ? (child['gender'] ?? 'other').toString() : 'other';
    if (!['male', 'female', 'other'].contains(gender)) gender = 'other';

    showAppFormSheet(
      context: context,
      title: isEdit ? '编辑儿童资料' : '添加儿童',
      subtitle: isEdit ? '修改后立即生效' : '填写宝宝的基本信息，之后可随时修改',
      icon: isEdit ? Icons.edit_rounded : Icons.child_care_rounded,
      submitText: isEdit ? '保存修改' : '创建档案',
      children: [
        AppTextField(
          controller: nameController,
          label: '宝宝姓名',
          hint: '例如：小明',
          prefixIcon: Icons.badge_outlined,
          required: true,
          maxLength: 20,
          textInputAction: TextInputAction.next,
        ),
        AppTextField(
          controller: ageController,
          label: '年龄',
          hint: '请输入年龄',
          prefixIcon: Icons.cake_outlined,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          maxLength: 2,
          textInputAction: TextInputAction.done,
          helperText: '用于生成适合该年龄段的习惯建议',
        ),
        _GenderSelector(
          value: gender,
          onChanged: (v) => gender = v,
        ),
      ],
      onSubmit: () async {
        final name = nameController.text.trim();
        final age = int.tryParse(ageController.text.trim()) ?? 0;
        if (name.isEmpty) {
          Get.snackbar('请填写姓名', '宝宝姓名不能为空',
              snackPosition: SnackPosition.BOTTOM);
          return false;
        }
        if (age < 1 || age > 18) {
          Get.snackbar('年龄不合适', '请输入 1-18 之间的年龄',
              snackPosition: SnackPosition.BOTTOM);
          return false;
        }
        final payload = {'name': name, 'age': age, 'gender': gender};
        final ok = isEdit
            ? await _childController.updateChild(child['id'], payload)
            : await _childController.createChild(payload);
        if (ok) {
          Get.snackbar('成功', isEdit ? '资料已更新' : '宝宝档案已创建',
              snackPosition: SnackPosition.BOTTOM);
        } else {
          Get.snackbar('失败', isEdit ? '修改失败，请重试' : '创建失败，请重试',
              snackPosition: SnackPosition.BOTTOM);
        }
        return ok;
      },
    );
  }

  void _deleteChild(BuildContext context, Map<String, dynamic> child) async {
    final id = Safe.asInt(child['id'], -1);
    if (id < 0) return;
    final ok = await showAppConfirm(
      context: context,
      title: '删除「${Safe.name(child)}」的档案？',
      message: '该儿童的打卡记录、积分流水和奖励兑换会一并删除，此操作不可恢复。',
      confirmText: '确认删除',
      danger: true,
    );
    if (ok != true) return;
    final success = await _childController.deleteChild(id);
    Get.snackbar(
      success ? '已删除' : '删除失败',
      success ? '档案已移除' : '请稍后重试',
      snackPosition: SnackPosition.BOTTOM,
    );
  }
}

/// 性别选择：大号分段按钮，比下拉框在手机上更好点。
class _GenderSelector extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;

  const _GenderSelector({required this.value, required this.onChanged});

  @override
  State<_GenderSelector> createState() => _GenderSelectorState();
}

class _GenderSelectorState extends State<_GenderSelector> {
  late String _value = widget.value;

  static const _options = [
    {'key': 'male', 'label': '男孩', 'icon': Icons.male_rounded},
    {'key': 'female', 'label': '女孩', 'icon': Icons.female_rounded},
    {'key': 'other', 'label': '暂不填写', 'icon': Icons.auto_awesome_rounded},
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '性别',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppTokens.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: _options.map((o) {
            final selected = _value == o['key'];
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                    right: o == _options.last ? 0 : 10),
                child: GestureDetector(
                  onTap: () {
                    setState(() => _value = o['key'] as String);
                    widget.onChanged(_value);
                  },
                  child: AnimatedContainer(
                    duration: AppTokens.durationFast,
                    height: 52,
                    decoration: BoxDecoration(
                      color: selected
                          ? AppTokens.primary.withOpacity(0.1)
                          : const Color(0xFFF7F8FC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: selected
                            ? AppTokens.primary
                            : const Color(0xFFE2E5EF),
                        width: selected ? 1.8 : 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          o['icon'] as IconData,
                          size: 18,
                          color: selected
                              ? AppTokens.primary
                              : AppTokens.textSecondary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          o['label'] as String,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? AppTokens.primary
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
  }
}
