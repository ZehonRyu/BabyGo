/// 与 pubspec.yaml 的 version 保持同步（由 scripts/release.sh 自动生成，勿手改）
class AppVersion {
  static const String version = '1.6.2';
  static const int buildNumber = 18;
  static String get label => '$version+$buildNumber';
}
