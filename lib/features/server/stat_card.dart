import 'package:flutter/widgets.dart';

import '../../ui/i18n_scope.dart';
import '../../ui/theme/theme.dart';

/// The card of a stat tile: read out as one label, with [child] drawn
/// inside.
class StatCard extends StatelessWidget {
  const StatCard({
    required this.label,
    required this.value,
    required this.sub,
    required this.child,
    super.key,
  });

  final String label;
  final String value;
  final String sub;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      label: context.t('mobile.server.stat_label', {
        'label': label,
        'value': value,
        'sub': sub,
      }),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(GpSpace.cardRadius),
          border: Border.all(color: c.border),
        ),
        child: child,
      ),
    );
  }
}
