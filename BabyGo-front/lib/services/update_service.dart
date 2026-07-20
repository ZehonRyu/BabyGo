import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:babygo_front/config/app_version.dart';
import 'package:babygo_front/services/api_service.dart';

class UpdateService extends GetxService {
  final ApiService _api = Get.find();

  final RxBool checking = false.obs;
  final Rxn<Map<String, dynamic>> latest = Rxn<Map<String, dynamic>>();

  Future<Map<String, dynamic>?> check({bool silent = false}) async {
    if (checking.value) return latest.value;
    checking.value = true;
    try {
      final remote = await _api.getAppVersion();
      latest.value = remote;
      final remoteBuild = (remote['latest_build'] is num)
          ? (remote['latest_build'] as num).toInt()
          : int.tryParse('${remote['latest_build']}') ?? 0;
      remote['has_update'] = remoteBuild > AppVersion.buildNumber;
      remote['local_version'] = AppVersion.version;
      remote['local_build'] = AppVersion.buildNumber;
      return remote;
    } catch (e) {
      if (!silent) {
        Get.snackbar('提示', '检查更新失败，请确认后端已启动', snackPosition: SnackPosition.BOTTOM);
      }
      return null;
    } finally {
      checking.value = false;
    }
  }

  Future<void> installOrOpen(Map<String, dynamic> remote) async {
    final url = (remote['apk_url'] ?? '').toString().trim();
    if (url.isEmpty) {
      Get.snackbar('提示', '管理员尚未配置下载地址（app_apk_url）', snackPosition: SnackPosition.BOTTOM);
      return;
    }
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok) {
      Get.snackbar('提示', '无法打开下载链接', snackPosition: SnackPosition.BOTTOM);
    }
  }
}
