import 'package:get/get.dart';
import 'package:babygo_front/services/api_service.dart';
import 'package:babygo_front/services/device_lock_service.dart';
import 'package:babygo_front/utils/safe.dart';
import 'dart:async';

class TomatoController extends GetxController {
  final ApiService _apiService = Get.find();

  RxMap<String, dynamic> currentTomato = RxMap<String, dynamic>({});
  RxInt remainingSeconds = 0.obs;
  RxString statusText = '准备开始'.obs;
  RxBool isRunning = false.obs;
  RxBool isLocked = false.obs;
  RxString remoteMessage = ''.obs;
  Timer? _timer;
  Timer? _pollTimer;
  int? _watchingChildId;

  int get currentTomatoId {
    final id = Safe.asInt(currentTomato['id'] ?? currentTomato['tomato_id'], -1);
    return id;
  }

  /// 当前专注主体：null 表示孩子模式；否则传统一主体，如 {'subject_type':'user'}。
  Map<String, dynamic>? subject;

  Future<bool> startTomato(int childId, int? taskId, int durationMinutes, String deviceType) async {
    try {
      final response = await _apiService.startTomato(childId, taskId, durationMinutes, deviceType,
          subject: subject);
      currentTomato
        ..clear()
        ..assignAll(Map<String, dynamic>.from(response));
      remainingSeconds.value = durationMinutes * 60;
      isRunning.value = true;
      isLocked.value = true;
      statusText.value = '专注中...';
      remoteMessage.value = '';
      _watchingChildId = childId;
      startTimer();
      startStatusPoll(childId);
      await DeviceLockService.startFocusLock();
      return true;
    } catch (e) {
      print('Start tomato error: $e');
      return false;
    }
  }

  void startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(Duration(seconds: 1), (timer) {
      if (remainingSeconds.value > 0) {
        remainingSeconds.value--;
      } else {
        stopTimer();
        completeTomato();
      }
    });
  }

  void startStatusPoll(int childId) {
    _pollTimer?.cancel();
    _watchingChildId = childId;
    _pollTimer = Timer.periodic(Duration(seconds: 3), (_) async {
      if (!isRunning.value || _watchingChildId == null) return;
      try {
        final status = await _apiService.getTomatoStatus(_watchingChildId!, subject: subject);
        final active = status['active'] == true || Safe.asInt(status['focus_status']) == 1;
        if (!active) {
          // 被家长远程终止或其它端结束
          await _handleRemoteEnded(status);
          return;
        }
        final remain = Safe.asInt(status['remaining_seconds'], remainingSeconds.value);
        if (remain >= 0) remainingSeconds.value = remain;
        final tid = Safe.asInt(status['tomato_id'], -1);
        if (tid >= 0) {
          currentTomato['id'] = tid;
          currentTomato['tomato_id'] = tid;
        }
        isLocked.value = Safe.asBool(status['lock_status'], true);
      } catch (e) {
        print('poll tomato status: $e');
      }
    });
  }

  Future<void> _handleRemoteEnded(Map<String, dynamic> status) async {
    stopTimer();
    _pollTimer?.cancel();
    isRunning.value = false;
    isLocked.value = false;
    final focus = Safe.asInt(status['focus_status']);
    if (focus == 3) {
      statusText.value = '家长已远程终止';
      remoteMessage.value = '爸爸妈妈结束了本次专注';
    } else {
      statusText.value = '专注已结束';
    }
    await DeviceLockService.stopFocusLock();
    currentTomato.clear();
  }

  void stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void stopPoll() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> completeTomato() async {
    isRunning.value = false;
    isLocked.value = false;
    statusText.value = '专注完成';
    stopPoll();
    await DeviceLockService.stopFocusLock();
    final id = currentTomatoId;
    if (id < 0) return;
    try {
      await _apiService.stopTomato(id, 2);
    } catch (e) {
      print('Complete tomato error: $e');
    }
    currentTomato.clear();
  }

  Future<void> stopTomato(int status) async {
    stopTimer();
    stopPoll();
    isRunning.value = false;
    isLocked.value = false;
    remainingSeconds.value = 0;
    await DeviceLockService.stopFocusLock();
    final id = currentTomatoId;
    try {
      if (id >= 0) {
        await _apiService.stopTomato(id, status);
      }
      if (status == 4) {
        statusText.value = '已放弃';
      } else if (status == 3) {
        statusText.value = '家长终止';
      }
    } catch (e) {
      print('Stop tomato error: $e');
    }
    currentTomato.clear();
  }

  Future<void> fetchTomatoStatus(int childId) async {
    if (isRunning.value && _watchingChildId == childId && _timer != null) {
      // 小星确认后已经通过 startTomato 进入倒计时，避免重复拉状态再开一组计时器
      return;
    }
    try {
      final response = await _apiService.getTomatoStatus(childId, subject: subject);
      final map = Map<String, dynamic>.from(response);
      final active = map['active'] == true || Safe.asInt(map['focus_status']) == 1;
      if (!active) {
        currentTomato.clear();
        remainingSeconds.value = 0;
        isRunning.value = false;
        isLocked.value = false;
        statusText.value = '准备开始';
        return;
      }
      // 统一 id 字段，兼容 tomato_id
      if (map['tomato_id'] != null && map['id'] == null) {
        map['id'] = map['tomato_id'];
      }
      currentTomato
        ..clear()
        ..assignAll(map);
      remainingSeconds.value = Safe.asInt(map['remaining_seconds'], 0);
      isRunning.value = true;
      isLocked.value = Safe.asBool(map['lock_status'], false);
      statusText.value = '专注中...';
      startTimer();
      startStatusPoll(childId);
    } catch (e) {
      print('Fetch tomato status error: $e');
      currentTomato.clear();
      remainingSeconds.value = 0;
      isRunning.value = false;
      isLocked.value = false;
    }
  }

  Future<bool> remoteStopTomato(int tomatoId) async {
    try {
      await _apiService.remoteStopTomato(tomatoId);
      return true;
    } catch (e) {
      print('Remote stop tomato error: $e');
      return false;
    }
  }

  @override
  void onClose() {
    stopTimer();
    stopPoll();
    DeviceLockService.stopFocusLock();
    super.onClose();
  }
}
