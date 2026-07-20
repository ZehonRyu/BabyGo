import 'package:get/get.dart';
import 'package:babygo_front/child_kid/views/kid_home.dart';
import 'package:babygo_front/child_kid/views/kid_check.dart';
import 'package:babygo_front/child_kid/views/kid_tomato.dart';
import 'package:babygo_front/child_kid/views/kid_reward.dart';
import 'package:babygo_front/child_kid/views/kid_promise.dart';

class KidRoutes {
  static const String HOME = '/kid/home';
  static const String CHECK = '/kid/check';
  static const String TOMATO = '/kid/tomato';
  static const String REWARD = '/kid/reward';
  static const String PROMISE = '/kid/promise';

  static final routes = [
    GetPage(name: HOME, page: () => KidHomeView()),
    GetPage(name: CHECK, page: () => KidCheckView()),
    GetPage(name: TOMATO, page: () => KidTomatoView()),
    GetPage(name: REWARD, page: () => KidRewardView()),
    GetPage(name: PROMISE, page: () => KidPromiseView()),
  ];
}