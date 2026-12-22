import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/i18n/translator.dart';
import '../../../ui/components/components.dart';
import '../../../ui/i18n_scope.dart';

/// Asks before leaving a settings page with unsaved changes.
Future<bool> confirmDiscardSettings(BuildContext context) {
  final t = I18nScope.of(context);
  return showConfirmSheet(
    context,
    title: t.text('mobile.settings.discard.title'),
    body: t.text('mobile.settings.discard.body'),
    confirmLabel: t.text('mobile.common.discard'),
  );
}

/// The warning after a `409` (the server changed elsewhere), with Reload.
List<Widget> changedElsewhereBanner(
  Translator t,
  Future<void> Function() reload,
) => [
  GpBanner(
    kind: GpBannerKind.warning,
    title: t.text('mobile.settings.changed_elsewhere.title'),
    body: t.text('mobile.settings.changed_elsewhere.body'),
  ),
  GpButton(
    label: t.text('mobile.settings.reload'),
    kind: GpButtonKind.secondary,
    onPressed: () => unawaited(reload()),
  ),
];

/// The notice under a settings page the user may only read.
class SettingsReadOnlyNotice extends StatelessWidget {
  const SettingsReadOnlyNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return GpNoticeCard(
      icon: GpIcons.eye,
      title: t.text('mobile.settings.read_only.title'),
      body: t.text('mobile.settings.read_only.body'),
    );
  }
}
