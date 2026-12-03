import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:babygo_front/routes/app_routes.dart';
import 'package:babygo_front/bindings/initial_bindings.dart';
import 'package:babygo_front/theme/app_theme.dart';
import 'package:babygo_front/theme/app_scroll_behavior.dart';
import 'package:babygo_front/theme/app_route_observer.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  await Hive.openBox('user_box');
  await Hive.openBox('settings_box');
  await Hive.openBox('child_box');
  await Hive.openBox('task_box');
  await Hive.openBox('check_box');
  await Hive.openBox('tomato_box');

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: '小成长星',
      initialRoute: AppRoutes.SPLASH,
      getPages: AppRoutes.routes,
      initialBinding: InitialBindings(),
      theme: AppTheme.light(),
      debugShowCheckedModeBanner: false,
      // 整页不弹跳、不拉伸：到边即停，避免「一屏放得下还能拽」。
      scrollBehavior: const AppScrollBehavior(),
      // 首页靠它感知「从子页面返回」，回来时刷新待办角标。
      navigatorObservers: [appRouteObserver],
      builder: (context, child) {
        // 不再用全屏 GestureDetector 抢焦点：那样点输入框会先失焦再聚焦，
        // 键盘看起来像弹了两次。改成输入框自己处理 onTapOutside。
        return child ?? const SizedBox.shrink();
      },
    );
  }
}
