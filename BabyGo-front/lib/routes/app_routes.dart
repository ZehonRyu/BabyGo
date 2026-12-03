import 'package:get/get.dart';
import 'package:babygo_front/views/splash/splash_view.dart';
import 'package:babygo_front/views/login/login_view.dart';
import 'package:babygo_front/views/role/role_select_view.dart';
import 'package:babygo_front/views/role/child_select_view.dart';
import 'package:babygo_front/views/home/home_view.dart';
import 'package:babygo_front/views/child/child_list_view.dart';
import 'package:babygo_front/views/task/task_list_view.dart';
import 'package:babygo_front/views/check/check_view.dart';
import 'package:babygo_front/views/tomato/tomato_view.dart';
import 'package:babygo_front/views/reward/reward_view.dart';
import 'package:babygo_front/views/promise/promise_view.dart';
import 'package:babygo_front/views/profile/profile_view.dart';
import 'package:babygo_front/views/check/check_reward_config_view.dart';
import 'package:babygo_front/views/stats/stats_view.dart';
import 'package:babygo_front/views/family/supervise_view.dart';
import 'package:babygo_front/views/settings/settings_view.dart';
import 'package:babygo_front/views/legal/legal_view.dart';
import 'package:babygo_front/widgets/voice_assistant.dart';
import 'package:babygo_front/child_kid/views/kid_home.dart';
import 'package:babygo_front/child_kid/views/kid_check.dart';
import 'package:babygo_front/child_kid/views/kid_tomato.dart';
import 'package:babygo_front/child_kid/views/kid_reward.dart';
import 'package:babygo_front/child_kid/views/kid_promise.dart';

class AppRoutes {
  static const String SPLASH = '/splash';
  static const String LOGIN = '/login';
  static const String ROLE_SELECT = '/role/select';
  static const String CHILD_SELECT = '/kid/select';
  static const String HOME = '/home';
  static const String CHILD_LIST = '/child/list';
  static const String TASK_LIST = '/task/list';
  static const String CHECK = '/check';
  static const String TOMATO = '/tomato';
  static const String REWARD = '/reward';
  static const String PROMISE = '/promise';
  static const String PROFILE = '/profile';
  static const String CHECK_REWARD_CONFIG = '/check/reward-config';
  static const String STATS = '/stats';
  static const String SUPERVISE = '/family/supervise';
  static const String SETTINGS = '/settings';
  static const String LEGAL_PRIVACY = '/legal/privacy';
  static const String LEGAL_AGREEMENT = '/legal/agreement';
  static const String ASSISTANT = '/assistant';

  static const String KID_HOME = '/kid/home';
  static const String KID_CHECK = '/kid/check';
  static const String KID_TOMATO = '/kid/tomato';
  static const String KID_REWARD = '/kid/reward';
  static const String KID_PROMISE = '/kid/promise';

  static final routes = [
    GetPage(name: SPLASH, page: () => SplashView()),
    GetPage(name: LOGIN, page: () => LoginView()),
    GetPage(name: ROLE_SELECT, page: () => RoleSelectView()),
    GetPage(name: CHILD_SELECT, page: () => ChildSelectView()),
    GetPage(name: HOME, page: () => HomeView()),
    GetPage(name: CHILD_LIST, page: () => ChildListView()),
    GetPage(name: TASK_LIST, page: () => TaskListView()),
    GetPage(name: CHECK, page: () => CheckView()),
    GetPage(name: TOMATO, page: () => TomatoView()),
    GetPage(name: REWARD, page: () => RewardView()),
    GetPage(name: PROMISE, page: () => PromiseView()),
    GetPage(name: PROFILE, page: () => ProfileView()),
    GetPage(name: CHECK_REWARD_CONFIG, page: () => CheckRewardConfigView()),
    GetPage(name: STATS, page: () => StatsView()),
    GetPage(name: SUPERVISE, page: () => SuperviseView()),
    GetPage(
      name: ASSISTANT,
      page: () => VoiceAssistantView(
        kidMode: Get.parameters['kid'] == '1',
        childId: int.tryParse(Get.parameters['child_id'] ?? ''),
      ),
    ),
    GetPage(name: SETTINGS, page: () => SettingsView()),
    GetPage(name: LEGAL_PRIVACY, page: () => const LegalView(kind: 'privacy')),
    GetPage(name: LEGAL_AGREEMENT, page: () => const LegalView(kind: 'agreement')),
    GetPage(name: KID_HOME, page: () => KidHomeView()),
    GetPage(name: KID_CHECK, page: () => KidCheckView()),
    GetPage(name: KID_TOMATO, page: () => KidTomatoView()),
    GetPage(name: KID_REWARD, page: () => KidRewardView()),
    GetPage(name: KID_PROMISE, page: () => KidPromiseView()),
  ];
}
