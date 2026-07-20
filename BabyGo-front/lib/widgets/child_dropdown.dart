import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/utils/safe.dart';

/// 安全的儿童下拉：用 id 做 value，避免 Map 引用不一致导致红屏。
class ChildDropdown extends StatelessWidget {
  final ChildController controller;
  final ValueChanged<Map<String, dynamic>>? onChanged;
  final bool fetchIfEmpty;

  const ChildDropdown({
    Key? key,
    required this.controller,
    this.onChanged,
    this.fetchIfEmpty = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (fetchIfEmpty && controller.children.isEmpty && !controller.isLoading.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (controller.children.isEmpty) controller.fetchChildren();
      });
    }

    return Obx(() {
      final items = controller.children.whereType<Map>().toList();
      if (items.isEmpty) {
        return InputDecorator(
          decoration: InputDecoration(
            border: OutlineInputBorder(),
            hintText: controller.isLoading.value ? '加载中...' : '暂无儿童，请先添加',
          ),
          child: Text(
            controller.isLoading.value ? '加载中...' : '暂无儿童',
            style: TextStyle(color: Colors.grey[600]),
          ),
        );
      }

      final selectedId = Safe.asInt(controller.selectedChild['id'], -1);
      final ids = items.map((c) => Safe.asInt(c['id'], -1)).where((id) => id >= 0).toList();
      final value = ids.contains(selectedId) ? selectedId : ids.first;

      // 若选中过期，同步到列表第一项
      if (!ids.contains(selectedId) && items.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          controller.selectChild(Map<String, dynamic>.from(items.first));
        });
      }

      return DropdownButtonFormField<int>(
        value: value,
        isExpanded: true,
        items: items.map((child) {
          final id = Safe.asInt(child['id'], -1);
          return DropdownMenuItem<int>(
            value: id,
            child: Text(Safe.name(child)),
          );
        }).toList(),
        onChanged: (id) {
          if (id == null) return;
          Map? found;
          for (final c in items) {
            if (Safe.asInt(c['id'], -1) == id) {
              found = c;
              break;
            }
          }
          if (found == null) return;
          final map = Map<String, dynamic>.from(found);
          controller.selectChild(map);
          onChanged?.call(map);
        },
        decoration: InputDecoration(border: OutlineInputBorder()),
      );
    });
  }
}
