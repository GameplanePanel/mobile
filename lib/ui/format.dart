import '../core/i18n/translator.dart';

String _two(int v) => v.toString().padLeft(2, '0');

/// `18:02` in the local time zone.
String clockTime(DateTime at) {
  final local = at.toLocal();
  return '${_two(local.hour)}:${_two(local.minute)}';
}

/// "Today 18:02", "Yesterday 21:14" or "2 Dec 04:00" for [at].
String whenText(Translator t, DateTime at, {DateTime? now}) {
  final local = at.toLocal();
  final today = (now ?? DateTime.now()).toLocal();
  final dayStart = DateTime(today.year, today.month, today.day);
  final thatDay = DateTime(local.year, local.month, local.day);
  final days = dayStart.difference(thatDay).inDays;
  final time = clockTime(local);
  if (days == 0) return t.text('mobile.time.today', args: {'time': time});
  if (days == 1) return t.text('mobile.time.yesterday', args: {'time': time});
  return t.text(
    'mobile.time.date',
    args: {
      'day': local.day,
      'month': t.text('mobile.time.month_${local.month}'),
      'time': time,
    },
  );
}

/// A byte count as "1.2 GB". [quantity] is the Kubernetes quantity text the
/// panel sends for a size (plain bytes, or with a `Ki`, `Mi`, `Gi`, `Ti`
/// suffix); text that is not a quantity is returned unchanged.
String sizeText(String quantity) {
  final match = RegExp(r'^(\d+(?:\.\d+)?)(Ki|Mi|Gi|Ti|k|M|G|T)?$')
      .firstMatch(quantity.trim());
  if (match == null) return quantity;
  final number = double.parse(match.group(1)!);
  final factor = switch (match.group(2)) {
    'Ki' => 1024.0,
    'Mi' => 1024.0 * 1024,
    'Gi' => 1024.0 * 1024 * 1024,
    'Ti' => 1024.0 * 1024 * 1024 * 1024,
    'k' => 1000.0,
    'M' => 1e6,
    'G' => 1e9,
    'T' => 1e12,
    _ => 1.0,
  };
  var value = number * factor;
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var unit = 0;
  while (value >= 1000 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final text = value >= 100 || unit == 0
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return '$text ${units[unit]}';
}

/// Short sizes for people: "512 B", "3.4 MB", "1.2 GB" (powers of 1024,
/// the units the dashboard shows).
String formatBytes(num? bytes) {
  if (bytes == null || bytes < 0) return '–';
  const units = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
  var v = bytes.toDouble();
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  final text = i == 0 || v >= 100
      ? v.round().toString()
      : v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  return '$text ${units[i]}';
}

/// Reads a Kubernetes quantity ("2Gi", "500Mi", "1.5", "250m") as a number
/// of bytes or cores; null when it is not one.
double? parseQuantity(String? text) {
  if (text == null) return null;
  final m = RegExp(r'^\s*([0-9.]+)\s*(Ki|Mi|Gi|Ti|Pi|k|M|G|T|P|m)?\s*$')
      .firstMatch(text);
  if (m == null) return null;
  final v = double.tryParse(m.group(1)!);
  if (v == null) return null;
  const factors = <String, double>{
    'Ki': 1024,
    'Mi': 1024 * 1024,
    'Gi': 1024 * 1024 * 1024,
    'Ti': 1024.0 * 1024 * 1024 * 1024,
    'Pi': 1024.0 * 1024 * 1024 * 1024 * 1024,
    'k': 1e3,
    'M': 1e6,
    'G': 1e9,
    'T': 1e12,
    'P': 1e15,
    'm': 1e-3,
  };
  return v * (factors[m.group(2)] ?? 1);
}

/// "1.2" cores from millicores.
String formatCores(num? millicores) {
  if (millicores == null) return '–';
  final v = millicores / 1000;
  return v >= 10
      ? v.round().toString()
      : v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
}

/// "Today 18:02", "Yesterday 21:14" or "2 Dec 04:00"; a dash for null.
String formatWhen(Translator t, DateTime? when) =>
    when == null ? '–' : whenText(t, when);

/// "2026-12-05".
String formatDate(DateTime t) {
  final l = t.toLocal();
  return '${l.year}-${_two(l.month)}-${_two(l.day)}';
}

/// "5 min ago", "3 h ago", "2 days ago", or "just now"; for the future
/// "in 5 min", "in 3 h", "in 2 days".
String formatAgo(Translator t, DateTime? when, {DateTime? now}) {
  if (when == null) return '–';
  final d = (now ?? DateTime.now()).difference(when);
  final future = d.isNegative;
  final a = d.abs();
  final String key;
  final int n;
  if (a.inMinutes < 1) {
    return t.text(future ? 'mobile.time.in_moments' : 'mobile.time.just_now');
  } else if (a.inHours < 1) {
    key = 'minutes';
    n = a.inMinutes;
  } else if (a.inDays < 1) {
    key = 'hours';
    n = a.inHours;
  } else {
    key = 'days';
    n = a.inDays;
  }
  return t.text(
    future ? 'mobile.time.in_$key' : 'mobile.time.${key}_ago',
    args: {'n': n},
  );
}

/// "45 s", "12 min", "3 h 20 min".
String formatDuration(Translator t, Duration d) {
  if (d.inMinutes < 1) {
    return t.text('mobile.time.seconds', args: {'n': d.inSeconds});
  }
  if (d.inHours < 1) {
    return t.text('mobile.time.minutes', args: {'n': d.inMinutes});
  }
  return t.text(
    'mobile.time.hours_minutes',
    args: {'h': d.inHours, 'm': d.inMinutes % 60},
  );
}
