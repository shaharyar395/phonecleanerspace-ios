String formatBytes(int bytes, {int fraction = 1}) {
  final sign = bytes < 0 ? '-' : '';
  var value = bytes.abs().toDouble();
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  if (unit == 0) return '$sign${value.toStringAsFixed(0)} ${units[unit]}';
  return '$sign${value.toStringAsFixed(fraction)} ${units[unit]}';
}

String formatDate(int ms) {
  if (ms <= 0) return 'Never';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[d.month - 1]} ${d.day}, ${d.year}';
}

String formatDuration(int ms) {
  final totalMinutes = ms ~/ 60000;
  if (totalMinutes < 1) return '<1m';
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours == 0) return '${minutes}m';
  return '${hours}h ${minutes}m';
}

int asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

bool asBool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value == 'true' || value == '1';
  return false;
}

String asString(Object? value) => value?.toString() ?? '';

Map<String, dynamic> asMap(Object? raw) {
  if (raw is Map) {
    return raw.map((key, value) => MapEntry(key.toString(), value));
  }
  return <String, dynamic>{};
}

List<Map<String, dynamic>> asMapList(Object? raw) {
  if (raw is! List) return const [];
  return raw
      .whereType<Map>()
      .map((entry) => entry.map((key, value) => MapEntry(key.toString(), value)))
      .toList();
}
