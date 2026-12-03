import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/utils/storage_util.dart';

class SplashView extends StatefulWidget {
  @override
  _SplashViewState createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView> {
  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(seconds: 2), () async {
      final userController = Get.find<UserController>();
      final childController = Get.find<ChildController>();
      final storage = StorageUtil();
      
      if (userController.isLoggedIn.value) {
        final role = storage.getRole();
        if (role == 'parent') {
          Get.offAllNamed('/home');
        } else if (role == 'child') {
          final currentChild = storage.getCurrentChild();
          if (currentChild != null) {
            await childController.fetchChildren();
            final rawId = currentChild['id'];
            final childId = rawId is int ? rawId : int.tryParse('$rawId');
            if (childId != null) {
              final entered = await userController.enterKidSession(childId);
              if (!entered) {
                Get.offAllNamed('/role/select');
                return;
              }
            }
            Get.offAllNamed('/kid/home');
          } else {
            Get.offAllNamed('/role/select');
          }
        } else {
          Get.offAllNamed('/role/select');
        }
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
