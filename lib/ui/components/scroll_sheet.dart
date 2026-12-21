import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'sheet.dart';

/// Shows a sheet with [title] and [options]; completes with the chosen
/// value, null when dismissed. Long lists scroll.
Future<T?> pickOption<T>(
  BuildContext context, {
  required String title,
  required List<GpOption<T>> options,
  String? body,
}) => showGpSheet<T>(
  context,
  builder: (context) => GpScrollSheet(
    title: title,
    body: body,
    children: [GpOptionList<T>(options: options)],
  ),
);

/// A bottom sheet with a title, an optional text and [children] that
/// scroll when they do not fit, then optional [actions] that stay at the
/// bottom.
class GpScrollSheet extends StatelessWidget {
  const GpScrollSheet({
    required this.title,
    required this.children,
    this.body,
    this.actions = const [],
    super.key,
  });

  final String title;
  final String? body;
  final List<Widget> children;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: GpSheetFrame(
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: GpText.sheetTitle.copyWith(color: c.foreground),
            ),
          ),
          if (body != null) ...[
            const SizedBox(height: 8),
            Text(body!, style: GpText.bodySmall.copyWith(color: c.muted)),
          ],
          const SizedBox(height: 16),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    children[i],
                  ],
                ],
              ),
            ),
          ),
          for (final a in actions) ...[const SizedBox(height: 12), a],
        ],
      ),
    );
  }
}
