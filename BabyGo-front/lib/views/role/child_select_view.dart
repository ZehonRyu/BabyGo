import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/utils/storage_util.dart';

class ChildSelectView extends StatelessWidget {
  final ChildController _childController = Get.find();
  final StorageUtil _storage = StorageUtil();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFFf5a623),
      appBar: AppBar(
        backgroundColor: Color(0xFFf5a623),
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Get.back(),
        ),
        title: Text(
          '选择宝宝',
          style: TextStyle(color: Colors.white),
        ),
      ),
      body: Obx(() {
        if (_childController.children.isEmpty) {
          return Center(
            child: Text(
              '暂无儿童档案',
              style: TextStyle(color: Colors.white70, fontSize: 16),
            ),
          );
        }

        return GridView.builder(
          padding: EdgeInsets.all(24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
          ),
          itemCount: _childController.children.length,
          itemBuilder: (context, index) {
            final child = _childController.children[index];
            return GestureDetector(
              onTap: () => _selectChild(child),
              child: Card(
                elevation: 8,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: Color(0xFFffe082),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Center(
                          child: Icon(
                            Icons.child_care,
                            size: 32,
                            color: Color(0xFFf5a623),
                          ),
                        ),
                      ),
                      SizedBox(height: 12),
                      Text(
                        child['name'] ?? '',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey[800],
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        '${child['age'] ?? 0}岁',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey[500],
                        ),
                      ),
                      SizedBox(height: 8),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                          color: Color(0xFFfff3e0),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${child['available_score'] ?? 0} 星星',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFf5a623),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      }),
    );
  }

  void _selectChild(Map<String, dynamic> child) {
    _childController.selectChild(child);
    Get.offAllNamed('/kid/home');
  }
}
