import 'package:flutter/widgets.dart';

import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';

/// "Backups": the third root screen.
class BackupsPane extends StatelessWidget {
  const BackupsPane({required this.active, this.wide = false, super.key});

  /// The tab is on show (it refreshes only then).
  final bool active;
  final bool wide;

  @override
  Widget build(BuildContext context) => GpPage(
    large: true,
    back: false,
    title: context.t('mobile.backups.title'),
    body: const GpListBody(children: []),
  );
}
