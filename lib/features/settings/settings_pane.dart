import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../panels/panels_scope.dart';

/// "Settings" tab. Only Sign out for now; the rest of the screen is built
/// with the settings of the app.
class SettingsPane extends StatefulWidget {
  const SettingsPane({super.key});

  @override
  State<SettingsPane> createState() => _SettingsPaneState();
}

class _SettingsPaneState extends State<SettingsPane> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _signOut() async {
    final panels = PanelsScope.read(context);
    final current = panels.current;
    if (current == null) return;
    final ok = await showConfirmSheet(
      context,
      title: context.t('mobile.settings.confirm_sign_out.title'),
      body: context.t('mobile.settings.confirm_sign_out.body'),
      confirmLabel: context.t('mobile.settings.sign_out'),
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await panels.signOut(current.id);
    } on Object {
      // The session stays on the phone: say so instead of looking signed out.
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => GpScreen(
    topBar: GpTopBar.large(
      title: context.t('mobile.settings.title'),
      subtitle: context.t('mobile.settings.subtitle'),
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        if (_failed) ...[
          GpBanner(
            kind: GpBannerKind.error,
            title: context.t('mobile.settings.sign_out_failed.title'),
            body: context.t('mobile.settings.sign_out_failed.body'),
          ),
          const SizedBox(height: 16),
        ],
        GpButton(
          label: context.t('mobile.settings.sign_out'),
          kind: GpButtonKind.secondary,
          busy: _busy,
          onPressed: () => unawaited(_signOut()),
        ),
      ],
    ),
  );
}
