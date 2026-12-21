import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/messages.dart';

/// An error banner with the text the panel error gives.
class PanelErrorBanner extends StatelessWidget {
  const PanelErrorBanner({required this.error, super.key});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final text = panelErrorText(I18nScope.of(context), error);
    return GpBanner(
      kind: GpBannerKind.error,
      title: text.title,
      body: text.body,
    );
  }
}
