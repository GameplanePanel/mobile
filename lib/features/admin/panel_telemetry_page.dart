part of 'panel_config_pages.dart';

/// "Telemetry" (`GET /admin/telemetry`): the basic and extended switches
/// (`PUT /admin/config/telemetry` `{sendMetrics, extended}`; extended goes
/// off with basic), where reports go, the last report, the install ID with
/// Reset (`POST /admin/telemetry/install-id`) and exactly what the next
/// report contains. When the installation turned telemetry off the
/// switches are disabled.
class TelemetrySettingsPage extends StatelessWidget {
  const TelemetrySettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final manage = sectionAllowed(
      SessionScope.of(context).perms,
      'telemetry',
      'manage',
    );
    return LoadedPage(
      title: t.text('mobile.panel.section.telemetry'),
      fetch: (c) => c.call('GET', '/admin/telemetry'),
      builder: (context, data, reload) {
        final off = data['operatorDisabled'].b;
        final basic = data.at('consent.basic').b;
        final extended = data.at('consent.extended').b;
        final id = data['installId'].os;
        final last = data.at('status.lastSuccessAt').time;
        final preview = data['preview'];
        final can = manage && !off;
        Future<void> save(bool b, bool e) async {
          final ok = await runCall(
            context,
            () => SessionScope.read(context).client.call(
              'PUT',
              '/admin/config/telemetry',
              body: {'sendMetrics': b, 'extended': b && e},
            ),
          );
          if (ok) await reload();
        }

        return GpListBody(
          top: 16,
          onRefresh: reload,
          children: [
            if (off)
              GpBanner(
                kind: GpBannerKind.info,
                title: t.text('mobile.telemetry.off_title'),
                body: t.text('mobile.telemetry.off_body'),
              ),
            GpGroup(
              children: [
                GpSwitchRow(
                  title: t.text('mobile.telemetry.basic'),
                  subtitle: t.text('mobile.telemetry.basic_body'),
                  value: basic,
                  onChanged: can ? (v) => unawaited(save(v, extended)) : null,
                ),
                GpSwitchRow(
                  title: t.text('mobile.telemetry.extended'),
                  subtitle: t.text('mobile.telemetry.extended_body'),
                  value: extended,
                  onChanged: can && basic
                      ? (v) => unawaited(save(basic, v))
                      : null,
                ),
              ],
            ),
            GpGroup(
              children: [
                GpInfoRow(
                  label: t.text('mobile.telemetry.sends_to'),
                  value:
                      data.at('destination.host').os ??
                      t.text('mobile.telemetry.nowhere'),
                ),
                GpInfoRow(
                  label: t.text('mobile.telemetry.last'),
                  value: last == null
                      ? t.text('mobile.telemetry.never')
                      : formatWhen(t, last),
                ),
                GpInfoRow(
                  label: t.text('mobile.telemetry.install_id'),
                  value: id ?? t.text('mobile.telemetry.none'),
                  mono: id != null,
                ),
                if (can && extended && id != null)
                  GpRow(
                    icon: GpIcons.refresh,
                    title: t.text('mobile.telemetry.reset'),
                    onPressed: () => unawaited(_reset(context, reload)),
                  ),
              ],
            ),
            if (!preview.isNull) ...[
              GpSectionLabel(t.text('mobile.telemetry.preview')),
              GpCodeBlock(
                text: const JsonEncoder.withIndent('  ').convert(preview.raw),
              ),
            ],
            if (!manage)
              ReadOnlyNotice(
                title: t.text('mobile.settings.read_only.title'),
                body: t.text('mobile.settings.read_only.body'),
              ),
          ],
        );
      },
    );
  }

  Future<void> _reset(
    BuildContext context,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.telemetry.reset_title'),
      body: t.text('mobile.telemetry.reset_body'),
      confirmLabel: t.text('mobile.telemetry.reset_action'),
    );
    if (!ok || !context.mounted) return;
    final done = await runCall(
      context,
      () => session.client.call('POST', '/admin/telemetry/install-id'),
      success: t.text('mobile.telemetry.reset_done'),
    );
    if (done) await reload();
  }
}
