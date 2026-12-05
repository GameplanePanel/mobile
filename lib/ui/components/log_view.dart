import 'package:flutter/widgets.dart';

import '../theme/theme.dart';

/// What a line of a log or console shows as.
enum GpLineKind { normal, dim, warning, error, success, command }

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
    super.key,
  });

  /// Oldest first.
  final List<GpLogLine> lines;
  final ScrollController? controller;

  /// Shown above the oldest line (for example "Load older lines").
  final Widget? header;

  static TextStyle style(BuildContext context) =>
      GpText.mono.copyWith(fontSize: 13.5, height: 1.5);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final base = style(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final count = lines.length + (header == null ? 0 : 1);
    return ListView.builder(
      controller: controller,
      reverse: true,
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottom),
      itemCount: count,
      itemBuilder: (context, i) {
        // reverse: index 0 is the newest line.
        final at = lines.length - 1 - i;
        if (at < 0) return header;
        final line = lines[at];
        final color = switch (line.kind) {
          GpLineKind.normal => c.foreground,
          GpLineKind.dim => c.muted,
          GpLineKind.warning => c.warning,
          GpLineKind.error => c.dangerSoftForeground,
          GpLineKind.success => c.success,
          GpLineKind.command => c.accent,
        };
        return Text(
          line.kind == GpLineKind.command ? '> ${line.text}' : line.text,
          style: base.copyWith(color: color),
        );
      },
    );
  }
}
