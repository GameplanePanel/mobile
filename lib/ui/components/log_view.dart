import 'package:flutter/widgets.dart';

import '../i18n_scope.dart';
import '../theme/theme.dart';

/// What a line of a log or console shows as. A [gap] line marks where a
/// stream reconnected; its text is the time of the reconnect.
enum GpLineKind { normal, dim, warning, error, success, command, gap }

/// One line of a [GpLogView].
class GpLogLine {
  const GpLogLine(this.text, [this.kind = GpLineKind.normal]);

  final String text;
  final GpLineKind kind;
}

final RegExp _errorLine = RegExp(r'\b(ERROR|SEVERE|FATAL|Exception)\b');
final RegExp _warnLine = RegExp(r'\b(WARN|WARNING)\b');

/// The kind of a game or pod log line, from its level.
GpLineKind classifyLine(String text) {
  if (_errorLine.hasMatch(text)) return GpLineKind.error;
  if (_warnLine.hasMatch(text)) return GpLineKind.warning;
  return GpLineKind.normal;
}

/// Monospace lines anchored to the bottom: the newest line is at the
/// bottom and stays in view while the user does not scroll.
class GpLogView extends StatelessWidget {
  const GpLogView({
    required this.lines,
    this.controller,
    this.header,
    this.marked,
    this.bottomPadding,
    this.physics,
    super.key,
  });

  /// Oldest first.
  final List<GpLogLine> lines;
  final ScrollController? controller;

  /// Shown above the oldest line (for example "Load older lines").
  final Widget? header;

  /// Lines that match a search: shown with a tinted background.
  final bool Function(GpLogLine line)? marked;

  /// Space under the newest line; the bottom inset of the screen plus 8
  /// when null.
  final double? bottomPadding;
  final ScrollPhysics? physics;

  /// Output text: JetBrains Mono 12 on a 17 px line.
  static TextStyle style(BuildContext context) =>
      GpText.mono.copyWith(fontSize: 12, height: 17 / 12);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final base = style(context);
    final bottom = bottomPadding ?? 8 + MediaQuery.paddingOf(context).bottom;
    final count = lines.length + (header == null ? 0 : 1);
    return ColoredBox(
      color: c.fieldBackground,
      child: ListView.builder(
        controller: controller,
        physics: physics,
        reverse: true,
        padding: EdgeInsets.only(top: 8, bottom: bottom),
        itemCount: count,
        itemBuilder: (context, i) {
          // reverse: index 0 is the newest line.
          final at = lines.length - 1 - i;
          if (at < 0) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: header,
            );
          }
          final line = lines[at];
          final color = switch (line.kind) {
            GpLineKind.normal => c.defaultForeground,
            GpLineKind.dim => c.muted,
            GpLineKind.warning => c.warningSoftForeground,
            GpLineKind.error => c.dangerSoftForeground,
            GpLineKind.success || GpLineKind.gap => c.successSoftForeground,
            GpLineKind.command => c.accentSoftForeground,
          };
          final text = switch (line.kind) {
            GpLineKind.command => '> ${line.text}',
            GpLineKind.gap => context.t('mobile.stream.gap_line', {
              'time': line.text,
            }),
            _ => line.text,
          };
          final mark = marked?.call(line) ?? false;
          return Container(
            color: mark ? c.defaultSoft : null,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Text(text, style: base.copyWith(color: color)),
          );
        },
      ),
    );
  }
}
