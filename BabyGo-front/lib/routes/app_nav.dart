import 'package:get/get.dart';
import 'package:babygo_front/routes/app_routes.dart';

/// 全应用统一的页面层级与返回逻辑。
///
/// 之前各页面依赖 AppBar 的隐式返回箭头，一旦某个入口用 `offAllNamed`
/// 清空导航栈，箭头就会消失，用户被困在当前页。这里把「每一页的上一层」
/// 显式声明出来，任何页面都能稳定退回，不会再出现没有返回按钮的情况。
class AppNav {
  AppNav._();

  /// 逻辑父页面表：栈里退无可退时用它兜底。
  static const Map<String, String> _parents = {
    // 家长端
    AppRoutes.PROFILE: AppRoutes.HOME,
    AppRoutes.CHILD_LIST: AppRoutes.HOME,
    AppRoutes.CHECK: AppRoutes.HOME,
    AppRoutes.CHECK_REWARD_CONFIG: AppRoutes.HOME,
    AppRoutes.TOMATO: AppRoutes.HOME,
    AppRoutes.REWARD: AppRoutes.HOME,
    AppRoutes.PROMISE: AppRoutes.HOME,
    AppRoutes.STATS: AppRoutes.HOME,
    AppRoutes.SUPERVISE: AppRoutes.HOME,
    AppRoutes.SETTINGS: AppRoutes.PROFILE,
    AppRoutes.TASK_LIST: AppRoutes.TOMATO,
    AppRoutes.BOND: AppRoutes.HOME,
    AppRoutes.BOND_JOURNAL: AppRoutes.BOND,
    AppRoutes.COACH: AppRoutes.HOME,
    AppRoutes.JOIN: AppRoutes.LOGIN,
    // 儿童端
    AppRoutes.KID_CHECK: AppRoutes.KID_HOME,
    AppRoutes.KID_TOMATO: AppRoutes.KID_HOME,
    AppRoutes.KID_REWARD: AppRoutes.KID_HOME,
    AppRoutes.KID_PROMISE: AppRoutes.KID_HOME,
  };

  static String parentOf(String? route) =>
      _parents[route ?? ''] ?? AppRoutes.HOME;

  /// 当前导航栈是否真的还能退一页。
  static bool canPop() {
    final navigator = Get.key.currentState;
    return navigator != null && navigator.canPop();
  }

  /// 统一返回：优先回上一页；栈已空则按层级表回到逻辑父页面。
  static void back({String? fallback}) {
    if (canPop()) {
      Get.back();
      return;
    }
    Get.offAllNamed(fallback ?? parentOf(Get.currentRoute));
  }

  /// 一键回各自的首页（家长 / 儿童）。
  static void goHome({bool kidMode = false}) {
    Get.offAllNamed(kidMode ? AppRoutes.KID_HOME : AppRoutes.HOME);
  }
}
