import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/utils/storage_util.dart';

class RoleSelectView extends StatefulWidget {
  @override
  _RoleSelectViewState createState() => _RoleSelectViewState();
}

class _RoleSelectViewState extends State<RoleSelectView> {
  final ChildController _childController = Get.find();
  final StorageUtil _storage = StorageUtil();
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFF667eea),
      body: SingleChildScrollView(
        child: Container(
          height: MediaQuery.of(context).size.height,
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(50),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 15,
                      spreadRadius: 3,
                    ),
                  ],
                ),
                child: Center(
                  child: Icon(
                    Icons.star,
                    size: 50,
                    color: Color(0xFF667eea),
                  ),
                ),
              ),
              SizedBox(height: 30),
              Text(
                '小成长星',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              SizedBox(height: 16),
              Text(
                '请选择您的身份',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.white70,
                ),
              ),
              SizedBox(height: 60),
              Card(
                elevation: 10,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => _selectRole('parent'),
                          style: ElevatedButton.styleFrom(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            backgroundColor: Color(0xFF667eea),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.person,
                                size: 32,
                                color: Colors.white,
                              ),
                              SizedBox(width: 16),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '我是家长',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                  Text(
                                    '管理儿童档案、配置任务奖励',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => _selectRole('child'),
                          style: ElevatedButton.styleFrom(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            backgroundColor: Color(0xFFf5a623),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.child_care,
                                size: 32,
                                color: Colors.white,
                              ),
                              SizedBox(width: 16),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '我是宝宝',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                  Text(
                                    '完成打卡任务、兑换奖励',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 40),
              TextButton(
                onPressed: () {
                  Get.find<UserController>().logout();
                  Get.offAllNamed('/login');
                },
                child: Text(
                  '切换账号',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _selectRole(String role) async {
    Get.find<UserController>().setRole(role);

    if (role == 'parent') {
      setState(() => _isLoading = true);
      try {
        await _childController.fetchChildren();
      } catch (e) {
        print('Fetch children error: $e');
      } finally {
        setState(() => _isLoading = false);
      }
      Get.offAllNamed('/home');
    } else {
      Get.find<UserController>().setRole('child');
      await _fetchChildren();
    }
  }

  Future<void> _fetchChildren() async {
    setState(() => _isLoading = true);
    try {
      await _childController.fetchChildren();
      if (_childController.children.isNotEmpty) {
        Get.toNamed('/kid/select');
      } else {
        Get.snackbar('提示', '暂无儿童档案，请先在家长端添加', snackPosition: SnackPosition.BOTTOM);
        Get.offAllNamed('/home');
      }
    } catch (e) {
      print('Fetch children error: $e');
      Get.snackbar('错误', '获取儿童列表失败', snackPosition: SnackPosition.BOTTOM);
    } finally {
      setState(() => _isLoading = false);
    }
  }
}
