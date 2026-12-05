import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/theme/theme.dart';
import '../compat/panel_info_scope.dart';
import '../panels/panels_scope.dart';
import 'app_info.dart';
import 'licences_page.dart';
import 'settings_page.dart';

/// About: the app mark, the app version, the panel version (read after
/// sign-in), the panel address, the licences and the privacy line.
class AboutPage extends StatelessWidget {
  const AboutPage({this.embedded = false, super.key});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final app = AppInfoScope.of(context);
    final panel = PanelsScope.of(context).current?.connection;
    final host = panel == null
        ? '–'
        : Uri.tryParse(panel.address)?.host ?? panel.address;
    final panelVersion = PanelInfoScope.versionOf(context);
    return SettingsPage(
      title: context.t('mobile.settings.about.title'),
      embedded: embedded,
      children: [
        const SizedBox(height: 8),
        const Center(child: GpAppMark()),
        const SizedBox(height: 8),
        Text(
          productNameText,
          textAlign: TextAlign.center,
          style: GpText.statValue.copyWith(
            color: c.foreground,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          context.t('mobile.about.tagline'),
          textAlign: TextAlign.center,
          style: GpText.caption.copyWith(color: c.muted),
        ),
        const SizedBox(height: 22),
        GpGroup(
          children: [
            GpRow(
              icon: GpIcons.info,
              title: context.t('mobile.about.app_version'),
              value: app.full,
            ),
            GpRow(
              icon: GpIcons.server,
              title: context.t('mobile.about.panel_version'),
              value: panelVersion ?? '–',
            ),
            GpRow(
              icon: GpIcons.lock,
              title: context.t('mobile.about.panel'),
              value: host,
            ),
          ],
        ),
        const SizedBox(height: 14),
        GpGroup(
          children: [
            GpRow(
              icon: GpIcons.fileText,
              title: context.t('mobile.about.licences'),
              chevron: true,
              onPressed: () =>
                  unawaited(pushScreen<void>(context, const LicencesPage())),
            ),
            GpRow(
              icon: GpIcons.shield,
              title: context.t('mobile.about.privacy.title'),
              subtitle: context.t('mobile.about.privacy.body'),
            ),
          ],
        ),
        SettingsNote(context.t('mobile.about.source')),
      ],
    );
  }
}

/// The product name; the same in every language.
const String productNameText = 'Gameplane';
