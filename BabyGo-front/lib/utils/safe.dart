/// Null-safe helpers for dynamic JSON maps from API.
class Safe {
  static String str(dynamic v, [String fallback = '']) {
    if (v == null) return fallback;
    final s = v.toString();
    return s == 'null' ? fallback : s;
  }

  static String name(dynamic mapOrName, [String fallback = '未命名']) {
    if (mapOrName is Map) {
      return str(mapOrName['name'], fallback);
    }
    return str(mapOrName, fallback);
  }

  static String initial(dynamic mapOrName, [String fallback = '?']) {
    final n = name(mapOrName, '');
    if (n.isEmpty) return fallback;
    return String.fromCharCode(n.runes.first);
  }

  static int asInt(dynamic v, [int fallback = 0]) {
    if (v == null) return fallback;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString()) ?? fallback;
  }

  static double asDouble(dynamic v, [double fallback = 0]) {
    if (v == null) return fallback;
    if (v is double) return v;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? fallback;
  }

  static bool asBool(dynamic v, [bool fallback = false]) {
    if (v == null) return fallback;
    if (v is bool) return v;
    final s = v.toString().toLowerCase();
    if (s == 'true' || s == '1') return true;
    if (s == 'false' || s == '0') return false;
    return fallback;
  }

  static String ageLabel(dynamic age) {
    if (age == null) return '';
    return '${asInt(age)}岁';
  }

  /// Resolve dropdown value so it is always one of [items] (by id), or null.
  static Map<String, dynamic>? matchById(
    List<dynamic> items,
    Map<String, dynamic>? selected,
  ) {
    if (items.isEmpty) return null;
    final selectedId = selected == null || selected.isEmpty
        ? null
        : selected['id']?.toString();
    if (selectedId != null) {
      for (final item in items) {
        if (item is Map && item['id']?.toString() == selectedId) {
          return Map<String, dynamic>.from(item);
        }
      }
    }
    final first = items.first;
    return first is Map ? Map<String, dynamic>.from(first) : null;
  }

  static Map<String, dynamic> mapOf(dynamic v) {
    if (v is Map<String, dynamic>) return v;
    if (v is Map) return Map<String, dynamic>.from(v);
    return <String, dynamic>{};
  }
}
