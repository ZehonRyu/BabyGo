import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

/// 儿童端内页统一骨架：浮动圆角顶栏 + 星空背景。
///
/// 顶栏用 ClipRRect 真正裁切；圆角镂空处透明，能看到下方背景，以及滚动时
/// 从顶栏底下钻上来的正文。不用 Scaffold.appBar（槽位是矩形，镂空会被
/// scaffold 底色填成米色/白色楔形）。
class KidPageScaffold extends StatelessWidget {
  final String title;
  final Color color;
  final Widget body;
  final List<Widget>? actions;
  final bool automaticallyImplyLeading;

  /// 传给 [AppBackButton.fallback]，例如番茄页回到 `/kid/home`。
  final String? backFallback;

  const KidPageScaffold({
    super.key,
    required this.title,
    required this.color,
    required this.body,
    this.actions,
    this.automaticallyImplyLeading = true,
    this.backFallback,
  });

  static const BorderRadius topBarRadius =
      BorderRadius.vertical(bottom: Radius.circular(24));

  /// 把顶栏高度塞进滚动内容的 padding，让正文能滚到顶栏下面。
  static Widget scrollBodyUnderHeader({
    required double topInset,
    required Widget body,
  }) {
    if (body is SingleChildScrollView) {
      final EdgeInsetsGeometry merged =
          (body.padding ?? EdgeInsets.zero).add(EdgeInsets.only(top: topInset));
      return SingleChildScrollView(
        key: body.key,
        controller: body.controller,
        scrollDirection: body.scrollDirection,
        reverse: body.reverse,
        primary: body.primary,
        physics: body.physics,
        dragStartBehavior: body.dragStartBehavior,
        clipBehavior: body.clipBehavior,
        restorationId: body.restorationId,
        keyboardDismissBehavior: body.keyboardDismissBehavior,
        padding: merged,
        child: body.child,
      );
    }
    return Padding(
      padding: EdgeInsets.only(top: topInset),
      child: body,
    );
  }

  /// 浮动、真正裁切的彩色顶栏；镂空透明。
  static Widget floatingHeader({
    required BuildContext context,
    required Color color,
    required String title,
    List<Widget>? actions,
    bool automaticallyImplyLeading = true,
    String? backFallback,
    BorderRadius borderRadius = topBarRadius,
  }) {
    final topPadding = MediaQuery.paddingOf(context).top;
    final trailing = (actions == null || actions.isEmpty)
        ? null
        : Row(mainAxisSize: MainAxisSize.min, children: actions);
    return ClipRRect(
      borderRadius: borderRadius,
      clipBehavior: Clip.antiAlias,
      child: ColoredBox(
        color: color,
        child: SizedBox(
          height: topPadding + kToolbarHeight,
          child: Padding(
            padding: EdgeInsets.only(top: topPadding),
            child: IconTheme(
              data: const IconThemeData(color: Colors.white),
              child: DefaultTextStyle(
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                  fontSize: 20,
                ),
                child: NavigationToolbar(
                  leading: automaticallyImplyLeading
                      ? SizedBox(
                          width: kToolbarHeight,
                          child: AppBackButton(
                            kidStyle: true,
                            fallback: backFallback,
                          ),
                        )
                      : null,
                  middle: Text(title),
                  centerMiddle: true,
                  trailing: trailing,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;
    final headerHeight = topPadding + kToolbarHeight;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        // 底色与儿童页背景一致；真正露在圆角镂空里的是上层 KidBackdrop/正文。
        // 顶栏本身不占用 Scaffold.appBar 槽位，所以不会出现矩形底色楔形。
        backgroundColor: AppTokens.kidBg,
        body: Stack(
          fit: StackFit.expand,
          children: [
            KidBackdrop(
              // 不透明渐变：半透明色会透出路由白底，圆角镂空里看起来像「白楔形」。
              colors: [
                Color.alphaBlend(color.withOpacity(0.18), AppTokens.kidBg),
                AppTokens.kidBg,
              ],
              kidMode: true,
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: scrollBodyUnderHeader(
                  topInset: headerHeight,
                  body: body,
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: floatingHeader(
                context: context,
                color: color,
                title: title,
                actions: actions,
                automaticallyImplyLeading: automaticallyImplyLeading,
                backFallback: backFallback,
              ),
            ),
          ],
        ),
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
