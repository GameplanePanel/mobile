import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/theme/theme.dart';
import '../panels/panels_scope.dart';
import 'settings_page.dart';

/// "Done in the dashboard" (FR-019): what the app leaves to the dashboard and
/// the panel address to copy. The app never opens the dashboard.
class DashboardPage extends StatefulWidget {
  const DashboardPage({this.embedded = false, super.key});

  final bool embedded;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final GpToastController _toast = GpToastController();

  @override
  void dispose() {
    _toast.dispose();
    super.dispose();
  }

  Future<void> _copy(String address) async {
    await Clipboard.setData(ClipboardData(text: address));
    if (!mounted) return;
    _toast.show(GpToastData(message: context.t('mobile.dashboard.copied')));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final address = PanelsScope.of(context).current?.connection.address ?? '';
    final page = SettingsPage(
      title: context.t('mobile.settings.dashboard.title'),
      embedded: widget.embedded,
      children: [
        Text(
          context.t('mobile.dashboard.intro'),
          style: GpText.bodySmall.copyWith(color: c.muted),
        ),
        const SizedBox(height: 14),
        GpGroup(
          children: [
            for (final (icon, id) in const [
              (GpIcons.server, 'mobile.dashboard.item.servers'),
              (GpIcons.fileText, 'mobile.dashboard.item.files'),
              (GpIcons.archive, 'mobile.dashboard.item.backups'),
              (GpIcons.users, 'mobile.dashboard.item.users'),
              (GpIcons.layers, 'mobile.dashboard.item.admin'),
            ])
              GpRow(icon: icon, title: context.t(id)),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          constraints: const BoxConstraints(minHeight: 68),
          padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(GpSpace.cardRadius),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.t('mobile.dashboard.panel_label'),
                      style: GpText.chip.copyWith(color: c.muted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      address,
                      style: GpText.mono.copyWith(color: c.foreground),
                    ),
                  ],
                ),
              ),
              GpIconButton(
                icon: GpIcons.copy,
                label: context.t('mobile.dashboard.copy'),
                onPressed: address.isEmpty
                    ? null
                    : () => unawaited(_copy(address)),
              ),
            ],
          ),
        ),
        SettingsNote(context.t('mobile.dashboard.note')),
      ],
    );
    return GpToastLayer(controller: _toast, child: page);
  }
}
