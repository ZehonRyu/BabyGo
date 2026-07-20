import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:babygo_front/routes/app_routes.dart';
import 'package:babygo_front/bindings/initial_bindings.dart';
import 'package:babygo_front/theme/app_theme.dart';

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
      builder: (context, child) {
        return GestureDetector(
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: child,
        );
      },
    );
  }
}
