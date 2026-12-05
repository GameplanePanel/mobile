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
