import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/page.dart';
import '../../ui/theme/theme.dart';
import 'add_panel_screen.dart';
import 'panels_controller.dart';
import 'panels_scope.dart';

/// "Panels" screen (`Screen / Panels` in `mobile.fig`): the panels on this
/// phone; switch, add and remove.
class PanelsPane extends StatefulWidget {
  const PanelsPane({this.closable = false, this.pushed = false, super.key});

  /// Shown as a pushed screen (from Sign in): a close button leads back.
  final bool closable;

  /// Opened from More: a back button leads back.
  final bool pushed;

  @override
  State<PanelsPane> createState() => _PanelsPaneState();
}

class _PanelsPaneState extends State<PanelsPane> {
  String? _removing;

  Future<void> _switch(PanelsController panels, PanelEntry entry) async {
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
        leading: widget.closable
            ? GpBarAction(
                icon: GpIcons.close,
                label: context.t('mobile.common.close'),
                onPressed: () =>
                    unawaited(Navigator.of(context).maybePop<void>()),
              )
            : widget.pushed && !PaneEmbed.of(context)
            ? GpBarAction(
                icon: GpIcons.back,
                label: context.t('mobile.common.back'),
                onPressed: () =>
                    unawaited(Navigator.of(context).maybePop<void>()),
              )
            : null,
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
          const SizedBox(height: 28),
          GpButton(
            label: context.t('mobile.panels.add'),
            kind: GpButtonKind.secondary,
            onPressed: () =>
                unawaited(pushScreen<void>(context, const AddPanelScreen())),
          ),
        ],
      ),
    );
  }
}
