import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:babygo_front/config/app_version.dart';
import 'package:babygo_front/services/api_service.dart';

class UpdateService extends GetxService {
  static const _installChannel = MethodChannel('com.babygo.app/updater');

  final ApiService _api = Get.find();
  final Dio _dio = Dio();

  final RxBool checking = false.obs;
  final RxBool downloading = false.obs;
  final RxDouble progress = 0.0.obs;
  final Rxn<Map<String, dynamic>> latest = Rxn<Map<String, dynamic>>();

  bool _prompted = false;
  String? _pendingInstallPath;

  @override
  void onReady() {
    super.onReady();
    WidgetsBinding.instance.addObserver(_LifecycleObserver(this));
    Future.delayed(const Duration(seconds: 2), () => promptIfNeeded());
  }

  Future<Map<String, dynamic>?> check({bool silent = false}) async {
    if (checking.value) return latest.value;
    checking.value = true;
    try {
      final remote = await _api.getAppVersion();
      latest.value = remote;
      final remoteBuild = _asInt(remote['latest_build']);
      final minBuild = _asInt(remote['min_supported_build']);
      final forceFlag = remote['force_update'] == true;
      remote['has_update'] = remoteBuild > AppVersion.buildNumber;
      remote['force_update'] = forceFlag || (minBuild > 0 && AppVersion.buildNumber < minBuild);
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

  Future<void> promptIfNeeded() async {
    final remote = await check(silent: true);
    if (remote == null || remote['has_update'] != true) return;
    final force = remote['force_update'] == true;
    if (_prompted && !force) return;
    _prompted = true;
    await showUpdateDialog(remote);
  }

  Future<void> showUpdateDialog(Map<String, dynamic> remote) async {
    if (Get.context == null) return;
    final force = remote['force_update'] == true;
    final version = '${remote['latest_version'] ?? ''} (${remote['latest_build'] ?? ''})';
    final notes = (remote['release_notes'] ?? '体验优化与稳定性提升').toString();
    final failed = false.obs;

    await Get.dialog(
      Obx(() => PopScope(
        // 必须随 failed 重建，否则强制更新下载失败后仍无法退出。
        // 注意顺序：写成 `!force || failed.value` 时，非强制更新会短路、完全不读
        // failed，Obx 会判定「没有可观察变量」并抛异常——release 下这个弹窗就只剩
        // 一层白，用户看到的就是白屏。所以把 failed.value 放前面。
        canPop: failed.value || !force,
        child: AlertDialog(
          title: Text(force ? '需要更新后才能继续使用' : '发现新版本'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('最新版本 $version'),
              const SizedBox(height: 8),
              Text(notes, style: const TextStyle(height: 1.4)),
              Obx(() {
                if (!downloading.value) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Column(
                    children: [
                      LinearProgressIndicator(value: progress.value <= 0 ? null : progress.value),
                      const SizedBox(height: 8),
                      Text('正在下载 ${(progress.value * 100).clamp(0, 100).toStringAsFixed(0)}%'),
                    ],
                  ),
                );
              }),
              Obx(() {
                if (!failed.value) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    '下载失败，可重试或稍后再说',
                    style: TextStyle(fontSize: 12, color: Get.theme.colorScheme.error),
                  ),
                );
              }),
            ],
          ),
          actions: [
            Obx(() {
              if (failed.value) {
                return TextButton(
                  onPressed: () => Get.back(),
                  child: const Text('稍后再说'),
                );
              }
              if (!force) {
                return TextButton(
                  onPressed: () => Get.back(),
                  child: const Text('稍后'),
                );
              }
              return const SizedBox.shrink();
            }),
            Obx(() => FilledButton(
                  onPressed: downloading.value
                      ? null
                      : () async {
                          failed.value = false;
                          final ok = await downloadAndInstall(remote);
                          failed.value = !ok;
                        },
                  child: Text(failed.value ? '重试' : '立即更新'),
                )),
          ],
        ),
      )),
      // Get.dialog 的 barrierDismissible 也是构建时快照，强制更新时保持不可点外部；
      // 失败后的退出走上面 PopScope 的 canPop。
      barrierDismissible: !force,
    );
  }

  /// 返回是否成功（供弹窗决定是否显示重试）。
  Future<bool> downloadAndInstall(Map<String, dynamic> remote) async {
    final url = (remote['apk_url'] ?? '').toString().trim();
    if (url.isEmpty) {
      Get.snackbar('提示', '还没有配置下载地址', snackPosition: SnackPosition.BOTTOM);
      return false;
    }
    if (!Platform.isAndroid) {
      await _openExternal(url);
      return true;
    }

    downloading.value = true;
    progress.value = 0;
    try {
      final dir = await getTemporaryDirectory();
      final build = _asInt(remote['latest_build']);
      // 文件名带 build：旧版本缓存不会误装。
      final file = File('${dir.path}/babygo-update-$build.apk');
      final expected = (remote['sha256'] ?? '').toString().trim().toLowerCase();

      final valid = await _isCachedValid(file, expected);
      if (!valid) {
        if (await file.exists()) {
          await file.delete();
        }
        await _dio.download(
          url,
          file.path,
          onReceiveProgress: (received, total) {
            if (total > 0) progress.value = received / total;
          },
          options: Options(
            responseType: ResponseType.bytes,
            followRedirects: true,
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(minutes: 5),
          ),
        );
        progress.value = 1;
        if (expected.isNotEmpty && !await _isCachedValid(file, expected)) {
          Get.snackbar('提示', '安装包校验失败，请重试', snackPosition: SnackPosition.BOTTOM);
          await file.delete();
          return false;
        }
      }

      return await _install(file.path);
    } on PlatformException catch (e) {
      _showInstallError(e);
      return false;
    } catch (e) {
      Get.snackbar('提示', '下载更新失败，请检查网络或稍后重试', snackPosition: SnackPosition.BOTTOM);
      return false;
    } finally {
      downloading.value = false;
    }
  }

  Future<bool> _isCachedValid(File file, String expected) async {
    if (!await file.exists()) return false;
    if (expected.isEmpty) return true;
    final digest = sha256.convert(await file.readAsBytes()).toString();
    return digest == expected;
  }

  Future<bool> _install(String path) async {
    try {
      final result = await _installChannel.invokeMethod('installApk', {'path': path});
      if (result is Map && result['needPermission'] == true) {
        _pendingInstallPath = path;
        Get.snackbar(
            '需要授权', '请在系统设置里允许「小成长星」安装未知应用，返回后会自动继续',
            snackPosition: SnackPosition.BOTTOM);
        return false;
      }
      _pendingInstallPath = null;
      return true;
    } on PlatformException catch (e) {
      _showInstallError(e);
      return false;
    }
  }

  void _showInstallError(PlatformException e) {
    if (e.code == 'NEED_PERMISSION') {
      Get.snackbar('提示', '请先允许「小成长星」安装未知应用，然后再点一次更新',
          snackPosition: SnackPosition.BOTTOM);
    } else {
      Get.snackbar('提示', '安装失败：${e.message ?? e.code}',
          snackPosition: SnackPosition.BOTTOM);
    }
  }

  /// 从系统设置页授权后返回时自动续装。
  void resumePendingInstall() {
    final path = _pendingInstallPath;
    if (path == null || downloading.value) return;
    _install(path);
  }

  /// 兼容旧入口（设置页原先直接打开下载链接）。
  Future<bool> installOrOpen(Map<String, dynamic> remote) => downloadAndInstall(remote);

  Future<void> _openExternal(String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok) {
      Get.snackbar('提示', '无法打开下载链接', snackPosition: SnackPosition.BOTTOM);
    }
  }

  int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('$value') ?? 0;
  }
}

class _LifecycleObserver with WidgetsBindingObserver {
  final UpdateService _service;
  _LifecycleObserver(this._service);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _service.resumePendingInstall();
    }
  }
}
