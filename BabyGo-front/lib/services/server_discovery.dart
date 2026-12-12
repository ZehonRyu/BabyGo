import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

/// 发现结果：api 为找到的地址（没找到为 null），report 为可复制的诊断文本。
class DiscoveryResult {
  final String? api;
  final String report;
  const DiscoveryResult({this.api, required this.report});
}

/// 局域网服务器发现：广播一个魔法包，等后端 UDP 应答 API 地址。
/// AP 隔离 / 无 Wi-Fi 时会超时返回 null，由手动输入兜底。
class ServerDiscovery {
  static const int port = 52416;
  static const List<int> magic = [66, 65, 66, 89, 71, 79, 95, 68, 73, 83, 67, 79, 86, 69, 82, 95, 86, 49];
  static const Duration timeout = Duration(seconds: 3);

  /// 诊断模式：除了返回结果，还带回广播过程信息，便于真机排查 AP 隔离/广播不转发问题。
  static Future<DiscoveryResult> diagnose() async {
    if (kIsWeb) return DiscoveryResult(api: null, report: 'Web 平台不支持 UDP 发现');
    RawDatagramSocket? socket;
    Timer? timer;
    final completer = Completer<String?>();
    final lines = <String>[];

    void finish(String? value) {
      if (!completer.isCompleted) completer.complete(value);
    }

    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      lines.add('本机 UDP 端口: ${socket.port}');
      lines.add('广播能力: ${socket.broadcastEnabled ? "已开启" : "未开启"}');
      timer = Timer(timeout, () => finish(null));

      socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = socket?.receive();
        if (datagram == null) return;
        lines.add('收到应答: ${datagram.address.address}:${datagram.port}');
        try {
          final body = jsonDecode(utf8.decode(datagram.data)) as Map<String, dynamic>;
          final api = body['api']?.toString() ?? '';
          if (api.startsWith('http')) {
            lines.add('应答 API: $api');
            timer?.cancel();
            finish(api);
          }
        } catch (e) {
          lines.add('应答解析失败: $e');
        }
      });

      socket.send(magic, InternetAddress('255.255.255.255'), port);
      lines.add('已发受限广播 → 255.255.255.255:$port');
      final interfaces = await NetworkInterface.list(
          includeLoopback: false, type: InternetAddressType.IPv4);
      var directedCount = 0;
      for (final interface in interfaces) {
        for (final address in interface.addresses) {
          final parts = address.address.split('.');
          if (parts.length == 4) {
            final directed = InternetAddress('${parts[0]}.${parts[1]}.${parts[2]}.255');
            socket.send(magic, directed, port);
            directedCount++;
            lines.add('本机 ${address.address} → 定向广播 $directed:$port');
          }
        }
      }
      if (directedCount == 0) lines.add('未找到 IPv4 网卡，可能未连 Wi-Fi');

      final api = await completer.future;
      if (api == null) lines.add('超时 ${timeout.inSeconds}s 未收到应答：检查后端是否启动、是否同网段、AP 是否隔离');
      return DiscoveryResult(api: api, report: lines.join('\n'));
    } catch (e) {
      return DiscoveryResult(api: null, report: '${lines.join('\n')}\n异常: $e');
    } finally {
      timer?.cancel();
      socket?.close();
    }
  }

  static Future<String?> discover() async {
    if (kIsWeb) return null;
    RawDatagramSocket? socket;
    Timer? timer;
    final completer = Completer<String?>();

    void finish(String? value) {
      if (!completer.isCompleted) completer.complete(value);
    }

    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      timer = Timer(timeout, () => finish(null));

      socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = socket?.receive();
        if (datagram == null) return;
        try {
          final body = jsonDecode(utf8.decode(datagram.data)) as Map<String, dynamic>;
          final api = body['api']?.toString() ?? '';
          if (api.startsWith('http')) {
            timer?.cancel();
            finish(api);
          }
        } catch (_) {}
      });

      // 受限广播（部分路由器/系统不转发）
      socket.send(magic, InternetAddress('255.255.255.255'), port);
      // 子网定向广播兜底：从本机 WiFi IP 推出 x.x.x.255
      for (final interface in await NetworkInterface.list(
          includeLoopback: false, type: InternetAddressType.IPv4)) {
        for (final address in interface.addresses) {
          final parts = address.address.split('.');
          if (parts.length == 4) {
            final directed = InternetAddress('${parts[0]}.${parts[1]}.${parts[2]}.255');
            socket.send(magic, directed, port);
          }
        }
      }
      return await completer.future;
    } catch (_) {
      return null;
    } finally {
      timer?.cancel();
      socket?.close();
    }
  }
}
