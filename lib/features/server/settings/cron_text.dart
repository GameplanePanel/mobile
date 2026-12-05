import '../../../core/i18n/translator.dart';

/// A five-field cron expression (minute hour day month weekday).
bool validCron(String expr) {
  final parts = expr.trim().split(RegExp(r'\s+'));
  if (parts.length != 5) return false;
  final field = RegExp(r'^[0-9*,/\-A-Za-z?]+$');
  return parts.every(field.hasMatch);
}

String _two(String n) => n.padLeft(2, '0');

/// The meaning of [expr] in words for the common shapes ("Every day at
/// 03:00", "Every 6 hours"), or null when it has another shape.
String? describeCron(Translator t, String expr) {
  if (!validCron(expr)) return null;
  final p = expr.trim().split(RegExp(r'\s+'));
  final (min, hour, day, month, week) = (p[0], p[1], p[2], p[3], p[4]);
  final number = RegExp(r'^\d+$');
  final every = RegExp(r'^\*/(\d+)$');
  if (day != '*' || month != '*') return null;
  final minEvery = every.firstMatch(min);
  if (minEvery != null && hour == '*' && week == '*') {
    return t.text(
      'mobile.cron.every_minutes',
      args: {'n': int.parse(minEvery.group(1)!)},
    );
  }
  if (!number.hasMatch(min)) return null;
  final hourEvery = every.firstMatch(hour);
  if (hourEvery != null && week == '*') {
    return t.text(
      'mobile.cron.every_hours',
      args: {'n': int.parse(hourEvery.group(1)!)},
    );
  }
  if (hour == '*' && week == '*') {
    return t.text('mobile.cron.hourly', args: {'minute': _two(min)});
  }
  if (!number.hasMatch(hour)) return null;
  final time = '${_two(hour)}:${_two(min)}';
  if (week == '*') {
    return t.text('mobile.cron.daily', args: {'time': time});
  }
  if (RegExp(r'^[0-7]$').hasMatch(week)) {
    final d = int.parse(week) % 7;
    return t.text(
      'mobile.cron.weekly',
      args: {'day': t.text('mobile.cron.day_$d'), 'time': time},
    );
  }
  return null;
}
