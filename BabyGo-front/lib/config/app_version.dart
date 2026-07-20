/// 与 pubspec.yaml 的 version 保持同步（避免额外原生插件拖垮国内构建网络）
class AppVersion {
  static const String version = '1.1.0';
  static const int buildNumber = 2;
  static String get label => '$version+$buildNumber';
}
