import 'package:flutter/widgets.dart';

import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../session/session.dart';

/// "Home": the first root screen.
class HomePane extends StatelessWidget {
  const HomePane({required this.active, this.wide = false, super.key});

  /// The tab is on show (it refreshes only then).
  final bool active;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return GpPage(
      large: true,
      back: false,
      title: context.t('mobile.home.title'),
      subtitle: session.host,
      body: const GpListBody(children: []),
    );
  }
}
