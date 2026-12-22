import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/messages.dart';

/// An error banner with the text the panel error gives.
/// Unlike [GpErrorBanner] (lib/ui/loadable.dart), it keeps the error style
/// when the panel cannot be reached, which is why both exist.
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
