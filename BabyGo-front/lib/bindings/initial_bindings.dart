import 'package:get/get.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/controllers/user_controller.dart';
import 'package:babygo_front/controllers/child_controller.dart';
import 'package:babygo_front/controllers/task_controller.dart';
import 'package:babygo_front/controllers/tomato_controller.dart';
import 'package:babygo_front/controllers/reward_controller.dart';
import 'package:babygo_front/services/update_service.dart';
import 'package:babygo_front/services/bond_service.dart';
import 'package:babygo_front/services/coach_service.dart';
import 'package:babygo_front/services/goal_service.dart';
import 'package:babygo_front/services/push_service.dart';
import 'package:babygo_front/controllers/bond_controller.dart';
import 'package:babygo_front/services/monitor_service.dart';
import 'package:babygo_front/services/location_service.dart';

class InitialBindings extends Bindings {
  @override
  void dependencies() {
    Get.put(ApiService());
    Get.put(UpdateService());
    Get.put(UserController());
    Get.put(ChildController());
    Get.put(TaskController());
    Get.put(TomatoController());
    Get.put(RewardController());
    Get.put(BondService());
    Get.put(CoachService());
    Get.put(GoalService());
    Get.put(BondController());
    Get.put(PushService());
    Get.put(MonitorService());
    Get.put(LocationService());
  }
}
