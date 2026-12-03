import 'package:flutter/material.dart';

/// 全局滚动行为：整页不弹跳、不拉伸。
///
/// 手机端最烦的就是「内容明明一屏放得下，还能整页拽一下」，
/// 所以这里统一改成 Clamping（到边即停），并去掉拉伸/水波纹过渡。
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    // 不要 glow，也不要 stretch：到边就停，视觉上完全静止。
    return child;
  }
}
