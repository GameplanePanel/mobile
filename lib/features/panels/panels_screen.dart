import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/theme/theme.dart';
import 'add_panel_screen.dart';
import 'panels_controller.dart';
import 'panels_scope.dart';

/// "Panels" (`Screen / Panels` in `mobile.fig`): the panels on this phone;
/// switch, add and remove.
class PanelsScreen extends StatefulWidget {
  const PanelsScreen({super.key});

  @override
  State<PanelsScreen> createState() => _PanelsScreenState();
}

class _PanelsScreenState extends State<PanelsScreen> {
  String? _removing;

  Future<void> _switch(PanelsController panels, PanelEntry entry) async {
    Navigator.of(context).popUntil((r) => r.isFirst);
    await panels.select(entry.id);
  }

  Future<void> _remove(PanelsController panels, PanelEntry entry) async {
    final host = _host(entry.connection.address);
    final ok = await showConfirmSheet(
      context,
      title: context.t('mobile.panels.confirm_remove.title', {'address': host}),
      body: context.t('mobile.panels.confirm_remove.body'),
      confirmLabel: context.t('mobile.panels.confirm_remove.action'),
    );
    if (!ok || !mounted) return;
    setState(() => _removing = entry.id);
    try {
      await panels.remove(entry.id);
    } on Object {
      // The entry stays listed; the user can try again.
    } finally {
      if (mounted) setState(() => _removing = null);
    }
  }

  static String _host(String address) => Uri.tryParse(address)?.host ?? address;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final panels = PanelsScope.of(context);
    final current = panels.current?.id;
    return GpScreen(
      topBar: GpTopBar.large(
        title: context.t('mobile.panels.title'),
        subtitle: context.t('mobile.panels.subtitle'),
        leading: GpBarAction(
          icon: GpIcons.close,
          label: context.t('mobile.common.close'),
          onPressed: () => unawaited(Navigator.of(context).maybePop<void>()),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        children: [
          for (final entry in panels.panels) ...[
            GpPanelRow(
              address: _host(entry.connection.address),
              account: entry.signedIn
                  ? context.t('mobile.panels.signed_in_as', {
                      'account': entry.connection.accountName,
                    })
                  : context.t('mobile.panels.signed_out'),
              current: entry.id == current,
              onPressed: _removing == null
                  ? () => unawaited(_switch(panels, entry))
                  : null,
              onRemove: _removing == null
                  ? () => unawaited(_remove(panels, entry))
                  : null,
            ),
            const SizedBox(height: 12),
          ],
          Text(
            context.t('mobile.panels.note'),
            style: GpText.small.copyWith(color: c.muted),
          ),
        ],
      ),
      bottomBar: GpActionBar(
        children: [
          GpButton(
            label: context.t('mobile.panels.add'),
            onPressed: () =>
                unawaited(pushScreen<void>(context, const AddPanelScreen())),
          ),
        ],
      ),
    );
  }
}
