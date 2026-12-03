import 'package:flutter/material.dart';
import 'package:babygo_front/routes/app_nav.dart';

/// 统一的返回按钮。
///
/// 不依赖 AppBar 的隐式箭头：即使当前页面是导航栈的根（例如被
/// `offAllNamed` 打开），也会回到该页的逻辑父页面，绝不会「点了没反应」。
class AppBackButton extends StatelessWidget {
  /// 栈为空时的兜底目的地，默认按页面层级表推导。
  final String? fallback;

  final Color color;
  final String tooltip;

  /// 儿童端：白色半透明圆底，触控面积更大。
  final bool kidStyle;

  const AppBackButton({
    super.key,
    this.fallback,
    this.color = Colors.white,
    this.tooltip = '返回',
    this.kidStyle = false,
  });

  @override
  Widget build(BuildContext context) {
    if (kidStyle) {
      return Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Center(
          child: Material(
            color: Colors.white.withOpacity(0.26),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => AppNav.back(fallback: fallback),
              child: const SizedBox(
                width: 38,
                height: 38,
                child: Icon(
                  Icons.arrow_back_rounded,
                  size: 23,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return IconButton(
      tooltip: tooltip,
      splashRadius: 22,
      icon: Icon(Icons.arrow_back_ios_new_rounded, size: 19, color: color),
      onPressed: () => AppNav.back(fallback: fallback),
    );
  }
}
