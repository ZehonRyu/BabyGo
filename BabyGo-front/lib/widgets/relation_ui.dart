import 'package:flutter/material.dart';

import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/app_back_button.dart';

/// 「一起」这一组的统一视觉语言。
///
/// 伴侣朋友 / 孩子 / AI 教练，数据是三套，外壳必须是同一套：
/// 同一个顶栏、同一张卡、同一行列表、同一种状态胶囊、同一种空态。
/// 差异只允许出现在图标和它的强调色上，不靠换整套版式来区分关系。
class RelationPalette {
  static const Color peer = Color(0xFFF5576C);
  static const Color child = AppTokens.primary;
  static const Color coach = Color(0xFF00A3A3);
}

/// 统一顶栏：所有关系页面的标题字号、对齐、底色、返回方式都一样。
class RelationAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;
  final Widget? leading;
  final bool showBack;

  const RelationAppBar({
    super.key,
    required this.title,
    this.actions,
    this.leading,
    this.showBack = true,
  });

  @override
  Widget build(BuildContext context) {
    return AppBar(
      leading: leading ?? (showBack ? const AppBackButton() : null),
      title: Text(
        title,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      backgroundColor: AppTokens.primary,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
      actions: actions,
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

/// 统一卡片：白色、16 圆角、同一层轻阴影、同一内边距。
class RelationCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final double radius;

  const RelationCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.radius = 16,
  });

  @override
  Widget build(BuildContext context) {
    final shell = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? Colors.white,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F1B2559),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
    if (onTap == null) return shell;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(radius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: shell,
      ),
    );
  }
}

/// 分组头：图标底色块 + 标题 + 副标题 + 右箭头。三组一模一样。
class RelationSectionHeader extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const RelationSectionHeader({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text(subtitle,
                      style: const TextStyle(fontSize: 12, color: AppTokens.textSecondary)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppTokens.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// 统一列表行：主标题 13.5/600，副标题 11.5 灰，右侧箭头。
class RelationRow extends StatelessWidget {
  final String name;
  final String detail;
  final VoidCallback onTap;
  final Widget? leading;
  final Widget? trailing;

  const RelationRow({
    super.key,
    required this.name,
    required this.detail,
    required this.onTap,
    this.leading,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 11, 12, 11),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 10)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  if (detail.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: AppTokens.textSecondary)),
                  ],
                ],
              ),
            ),
            if (trailing != null)
              trailing!
            else
              const Icon(Icons.chevron_right_rounded,
                  size: 18, color: AppTokens.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// 统一状态胶囊：进行中 / 待确认 / 已结束等，都用同一种形状与字号。
class RelationStatusChip extends StatelessWidget {
  final String label;
  final Color color;
  final bool outlined;

  const RelationStatusChip({
    super.key,
    required this.label,
    required this.color,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: outlined ? Colors.white : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(99),
        border: outlined ? Border.all(color: color.withValues(alpha: 0.45)) : null,
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}

/// 统一空态：大圆图标 + 一句话 + 一个主按钮。
class RelationEmpty extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String hint;
  final String? actionLabel;
  final VoidCallback? onAction;

  const RelationEmpty({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.hint,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 46, color: color),
            ),
            const SizedBox(height: 18),
            Text(title,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600, color: AppTokens.textPrimary)),
            const SizedBox(height: 6),
            Text(hint,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13.5, color: AppTokens.textSecondary)),
            if (onAction != null && actionLabel != null) ...[
              const SizedBox(height: 22),
              SizedBox(
                width: 190,
                height: 46,
                child: FilledButton.icon(
                  onPressed: onAction,
                  icon: const Icon(Icons.add_rounded, size: 19),
                  label: Text(actionLabel!),
                  style: FilledButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTokens.radiusMd)),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 统一的小节标题（详情页面用），和首页分组头同一套字号与间距。
class RelationSectionTitle extends StatelessWidget {
  final String title;
  final Widget? action;

  const RelationSectionTitle({super.key, required this.title, this.action});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(title,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}
