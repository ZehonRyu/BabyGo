import 'package:intl/intl.dart';

class DateUtil {
  static String formatDateTime(dynamic dateTimeStr) {
    final raw = dateTimeStr?.toString() ?? '';
    if (raw.isEmpty || raw == 'null') return '—';
    try {
      final dateTime = DateTime.parse(raw);
      return DateFormat('yyyy-MM-dd HH:mm:ss').format(dateTime);
    } catch (e) {
      return raw;
    }
  }

  static String formatDate(dynamic dateStr) {
    final raw = dateStr?.toString() ?? '';
    if (raw.isEmpty || raw == 'null') return '—';
    try {
      final dateTime = DateTime.parse(raw);
      return DateFormat('yyyy-MM-dd').format(dateTime);
    } catch (e) {
      return raw;
    }
  }

  static String formatTime(int? seconds) {
    final total = seconds ?? 0;
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final secs = total % 60;
    
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  static String getWeekDay(dynamic dateStr) {
    final raw = dateStr?.toString() ?? '';
    if (raw.isEmpty || raw == 'null') return '';
    try {
      final dateTime = DateTime.parse(raw);
      final weekdays = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
      return weekdays[dateTime.weekday % 7];
    } catch (e) {
      return '';
    }
  }
}
