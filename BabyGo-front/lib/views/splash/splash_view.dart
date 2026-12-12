import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/services/server_discovery.dart';
import 'package:babygo_front/services/push_service.dart';
import 'package:babygo_front/utils/storage_util.dart';

class SplashView extends StatefulWidget {
  @override
  _SplashViewState createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView> {
  @override
  void initState() {
    super.initState();
    final storage = StorageUtil();
    // 与 2 秒启动动画并行，避免串行把启动拖到 5 秒。
    final discovery = storage.getApiBaseUrlOverride() != null
        ? Future<String?>.value()
        : ServerDiscovery.discover();

    Future.wait([
      Future.delayed(const Duration(seconds: 2)),
      discovery,
    ]).then((results) async {
      final found = results[1] as String?;
      if (found != null && found.isNotEmpty &&
          storage.getApiBaseUrlOverride() == null) {
        storage.saveApiBaseUrlOverride(found);
      }
      final userController = Get.find<UserController>();
      final childController = Get.find<ChildController>();

      if (userController.isLoggedIn.value) {
        // 地址确定后再连推送，避免连到旧 IP。
        PushService().start();
        // 登录后不问身份，直接进我的空间；只有孩子会话才进小孩视图。
        if (userController.isKidSession) {
          final childId = storage.getSessionChildId();
          if (childId == null) {
            // 孩子账号还没加入任何家庭：只能看到「输入 6 位码」。
            Get.offAllNamed('/join');
            return;
          }
          await childController.fetchChildren();
          Map<String, dynamic>? matched;
          for (final e in childController.children) {
            final map = Map<String, dynamic>.from(e as Map);
            if ('${map['id']}' == '$childId') {
              matched = map;
              break;
            }
          }
          if (matched != null) {
            childController.selectedChild.assignAll(matched);
            storage.saveCurrentChild(matched);
          }
          Get.offAllNamed('/kid/home');
          return;
        }
        Get.offAllNamed('/main');
      } else {
        Get.offAllNamed('/login');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFF5B6CFF),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 132,
              height: 132,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(36),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 24,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              padding: EdgeInsets.all(10),
              child: Image.asset(
                'assets/images/mascot.png',
                fit: BoxFit.contain,
              ),
            ),
            SizedBox(height: 28),
            Text(
              '小成长星',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            SizedBox(height: 10),
            Text(
              '儿童成长激励打卡App',
              style: TextStyle(
                fontSize: 16,
                color: Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
