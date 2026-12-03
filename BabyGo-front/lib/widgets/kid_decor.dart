import 'package:flutter/material.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/widgets/app_back_button.dart';

/// 儿童向通用背景：柔和渐变 + 缓慢漂浮的星星/圆点。
/// 所有装饰都不参与点击，不会挡住业务内容。
class KidBackdrop extends StatefulWidget {
  final Widget child;
  final List<Color> colors;
  final bool kidMode;

  const KidBackdrop({
    super.key,
    required this.child,
    this.colors = const [AppTokens.skyTop, AppTokens.skyBottom],
    this.kidMode = false,
  });

  @override
  State<KidBackdrop> createState() => _KidBackdropState();
}

class _KidBackdropState extends State<KidBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 7),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: widget.colors,
              ),
            ),
          ),
        ),
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = Curves.easeInOut.transform(_controller.value);
              return Stack(
                children: [
                  _floating(
                    left: size.width * 0.08,
                    top: size.height * 0.10 + t * 22,
                    size: 42,
                    color: Colors.white.withOpacity(0.28),
                    icon: Icons.star_rounded,
                  ),
                  _floating(
                    left: size.width * 0.78,
                    top: size.height * 0.16 - t * 18,
                    size: 30,
                    color: Colors.white.withOpacity(0.22),
                    icon: Icons.auto_awesome_rounded,
                  ),
                  _floating(
                    left: size.width * 0.62,
                    top: size.height * 0.72 + t * 16,
                    size: 52,
                    color: Colors.white.withOpacity(0.16),
                    icon: Icons.bubble_chart_rounded,
                  ),
                  if (widget.kidMode) ...[
                    _floating(
                      left: size.width * 0.18,
                      top: size.height * 0.56 - t * 14,
                      size: 34,
                      color: AppTokens.kidPink.withOpacity(0.22),
                      icon: Icons.favorite_rounded,
                    ),
                    _floating(
                      left: size.width * 0.84,
                      top: size.height * 0.48 + t * 20,
                      size: 38,
                      color: AppTokens.star.withOpacity(0.28),
                      icon: Icons.star_rounded,
                    ),
                  ],
                ],
              );
            },
          ),
        ),
        Positioned.fill(child: widget.child),
      ],
    );
  }

  Widget _floating({
    required double left,
    required double top,
    required double size,
    required Color color,
    required IconData icon,
  }) {
    return Positioned(
      left: left,
      top: top,
      child: Icon(icon, size: size, color: color),
    );
  }
}

/// 按下去会轻微回弹的卡片，用于儿童端的大按钮。
class PressableCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final List<Color> colors;
  final double radius;

  const PressableCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(20),
    this.colors = const [Colors.white, Colors.white],
    this.radius = 22,
  });

  @override
  State<PressableCard> createState() => _PressableCardState();
}

class _PressableCardState extends State<PressableCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _pressed ? 0.96 : 1,
      duration: AppTokens.durationFast,
      curve: Curves.easeOut,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: Container(
          padding: widget.padding,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: widget.colors,
            ),
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: [
              BoxShadow(
                color: widget.colors.last.withOpacity(0.28),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// 儿童端内页统一骨架：圆角顶栏 + 星空背景。
class KidPageScaffold extends StatelessWidget {
  final String title;
  final Color color;
  final Widget body;
  final List<Widget>? actions;
  final bool automaticallyImplyLeading;

  const KidPageScaffold({
    super.key,
    required this.title,
    required this.color,
    required this.body,
    this.actions,
    this.automaticallyImplyLeading = true,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTokens.kidBg,
      appBar: AppBar(
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1),
        ),
        backgroundColor: color,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
        leading: automaticallyImplyLeading
            ? const AppBackButton(kidStyle: true)
            : null,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
        ),
        actions: actions,
      ),
      body: KidBackdrop(
        colors: [color.withOpacity(0.16), AppTokens.kidBg],
        kidMode: true,
        child: body,
      ),
    );
  }
}

/// 带光晕的胶囊标签，用于身份、奖励、等级等状态。
class KidChip extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;

  const KidChip({
    super.key,
    required this.text,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
