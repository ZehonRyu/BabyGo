import 'package:flutter/material.dart';

/// 全局路由观察者。
///
/// 首页的「待办角标」（待审核 / 待兑换 / 待确认）是从后端 home-summary 拉的数字。
/// 之前只在 initState 拉一次，所以去奖励页审批完再返回，红点还停在旧数字上。
/// 用 RouteAware 的 didPopNext 在「回到首页」时重新拉一次，红点才会跟着消失。
final RouteObserver<PageRoute<dynamic>> appRouteObserver =
    RouteObserver<PageRoute<dynamic>>();
