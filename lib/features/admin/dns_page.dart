import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../core/i18n/translator.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/page.dart';
import '../session/session.dart';
import 'admin_common.dart';

GpTag _stateTag(Translator t, J z) {
  if (z['paused'].b) {
    return GpTag(label: t.text('mobile.dns.paused'), tone: GpTone.warning);
  }
  return switch (z['state'].s) {
    'Ready' => GpTag(label: t.text('mobile.dns.ready'), tone: GpTone.success),
    'Error' ||
    'Failed' => GpTag(label: t.text('mobile.dns.error'), tone: GpTone.danger),
    _ => GpTag(label: z['state'].os ?? t.text('mobile.clusters.unknown')),
  };
}

/// "DNS zones" (`config:manage`): the domains server names are published
/// under (`GET /dns/zones`) with kind, cluster and state. A zone opens its
/// page. A `404` or `501` means the DNS part is not installed. Adding a
/// zone is done in the dashboard (it needs provider credentials).
class DnsZonesPage extends StatelessWidget {
  const DnsZonesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return LoadedPage(
      title: t.text('mobile.dns.title'),
      fetch: (c) async {
        try {
          return await c.call('GET', '/dns/zones');
        } on ApiError catch (e) {
          if (e.status == 404 || e.status == 501) {
            return const J({'notEnabled': true});
          }
          rethrow;
        }
      },
      builder: (context, data, reload) {
        if (data['notEnabled'].b) {
          return GpListBody(
            top: 16,
            children: [
              GpEmptyState(
                icon: GpIcons.globe,
                title: t.text('mobile.dns.not_enabled.title'),
                body: t.text('mobile.dns.not_enabled.body'),
              ),
            ],
          );
        }
        final zones = rowsOf(data);
        return GpListBody(
          onRefresh: reload,
          children: [
            if (zones.isEmpty)
              GpEmptyState(
                icon: GpIcons.globe,
                title: t.text('mobile.dns.empty.title'),
                body: t.text('mobile.dns.empty.body'),
              )
            else
              GpGroup(
                children: [
                  for (final z in zones)
                    GpListRow(
                      leading: const GpLeadingTile(icon: GpIcons.globe),
                      title: z['zone'].os ?? z['name'].s,
                      subtitle: [
                        t.text(
                          'mobile.dns.kind.${z['kind'].s}',
                          fallback: z['kind'].s,
                        ),
                        ?z['provider'].os,
                        z['cluster'].s,
                      ].where((v) => v.isNotEmpty).join(' · '),
                      tag: _stateTag(t, z),
                      chevron: true,
                      onPressed: () => unawaited(_open(context, z, reload)),
                    ),
                ],
              ),
            Text(t.text('mobile.dns.add_in_dashboard')),
          ],
        );
      },
    );
  }

  Future<void> _open(
    BuildContext context,
    J z,
    Future<void> Function() reload,
  ) async {
    await pushScreen<void>(context, DnsZonePage(zone: z));
    await reload();
  }
}

/// One zone: kind, cluster, TTL, last sync and records; Test
/// (`POST /dns/zones/{name}/test`), Pause or Resume (`PATCH` with
/// `paused`), Disconnect (`DELETE`), and its records
/// (`GET /dns/zones/{name}/records`, with their owner) where an admin's
/// own record can be deleted.
class DnsZonePage extends StatefulWidget {
  const DnsZonePage({required this.zone, super.key});

  final J zone;

  @override
  State<DnsZonePage> createState() => _DnsZonePageState();
}

class _DnsZonePageState extends State<DnsZonePage> {
  int _tab = 0;
  late J _zone = widget.zone;
  Loadable<J>? _records;

  String get _name => _zone['name'].s;
  String get _path => '/dns/zones/${Uri.encodeComponent(_name)}';

  @override
  void dispose() {
    _records?.dispose();
    super.dispose();
  }

  Loadable<J> get _recordsLoad {
    final r = _records;
    if (r != null) return r;
    final session = SessionScope.read(context);
    final load = Loadable<J>(
      () => session.client.call('GET', '$_path/records'),
      session: session,
    );
    unawaited(load.load());
    return _records = load;
  }

  Future<void> _reloadZone() async {
    final session = SessionScope.read(context);
    try {
      final z = await session.client.call('GET', _path);
      if (mounted) setState(() => _zone = z);
    } on PanelException catch (e) {
      await session.handle(e);
    }
  }

  Future<void> _test() async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final done = await runCall(
      context,
      () => session.client.call('POST', '$_path/test'),
      success: t.text('mobile.dns.test_requested'),
    );
    if (done) await _reloadZone();
  }

  Future<void> _pause(bool paused) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final done = await runCall(
      context,
      () => session.client.call('PATCH', _path, body: {'paused': paused}),
      success: t.text('mobile.settings.saved'),
    );
    if (done) await _reloadZone();
  }

  Future<void> _disconnect() async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final label = _zone['zone'].os ?? _name;
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.dns.disconnect_title', args: {'name': label}),
      body: t.text('mobile.dns.disconnect_body'),
      confirmLabel: t.text('mobile.dns.disconnect'),
    );
    if (!ok || !mounted) return;
    final done = await runCall(
      context,
      () => session.client.call('DELETE', _path),
      success: t.text('mobile.dns.disconnected', args: {'name': label}),
    );
    if (done && mounted) Navigator.of(context).pop<void>();
  }

  Future<void> _deleteRecord(J r) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final ok = await showConfirmSheet(
      context,
      title: t.text(
        'mobile.dns.delete_record_title',
        args: {'name': '${r['type'].s} ${r['name'].s}'},
      ),
      body: t.text('mobile.dns.delete_record_body'),
      confirmLabel: t.text('mobile.common.delete'),
    );
    if (!ok || !mounted) return;
    final done = await runCall(
      context,
      () => session.client.call(
        'DELETE',
        '$_path/records/${Uri.encodeComponent(r['id'].s)}',
      ),
    );
    if (done) await _records?.load();
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final z = _zone;
    final paused = z['paused'].b;
    return GpPage(
      title: z['zone'].os ?? _name,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: GpSegmented(
              labels: [
                t.text('mobile.clusters.overview'),
                t.text('mobile.dns.records'),
              ],
              selected: _tab,
              onSelected: (i) => setState(() => _tab = i),
            ),
          ),
          Expanded(
            child: _tab == 0
                ? GpListBody(
                    top: 16,
                    onRefresh: _reloadZone,
                    children: [
                      if ((z['message'].os ?? '').isNotEmpty &&
                          z['state'].s != 'Ready')
                        GpBanner(
                          kind: GpBannerKind.error,
                          title: t.text('mobile.dns.error'),
                          body: z['message'].s,
                        ),
                      GpGroup(
                        children: [
                          GpInfoRow(
                            label: t.text('mobile.dns.state'),
                            value: _stateTag(t, z).label,
                          ),
                          GpInfoRow(
                            label: t.text('mobile.dns.kind_label'),
                            value: t.text(
                              'mobile.dns.kind.${z['kind'].s}',
                              fallback: z['kind'].s,
                            ),
                          ),
                          if (z['provider'].os != null)
                            GpInfoRow(
                              label: t.text('mobile.dns.provider'),
                              value: z['provider'].s,
                            ),
                          GpInfoRow(
                            label: t.text('mobile.dns.cluster'),
                            value: z['cluster'].s,
                          ),
                          GpInfoRow(
                            label: 'TTL',
                            value: '${z['defaultTTL'].i ?? 0} s',
                          ),
                          GpInfoRow(
                            label: t.text('mobile.dns.last_sync'),
                            value: formatWhen(t, z['lastSyncTime'].time),
                          ),
                          GpInfoRow(
                            label: t.text('mobile.dns.records'),
                            value: '${z['ownedRecords'].i ?? 0}',
                          ),
                        ],
                      ),
                      GpButton(
                        label: t.text('mobile.dns.test'),
                        kind: GpButtonKind.secondary,
                        onPressed: () => unawaited(_test()),
                      ),
                      GpButton(
                        label: paused
                            ? t.text('mobile.schedule.resume')
                            : t.text('mobile.schedule.pause'),
                        kind: GpButtonKind.secondary,
                        onPressed: () => unawaited(_pause(!paused)),
                      ),
                      GpButton(
                        label: t.text('mobile.dns.disconnect'),
                        kind: GpButtonKind.danger,
                        onPressed: () => unawaited(_disconnect()),
                      ),
                    ],
                  )
                : LoadView<J>(
                    loadable: _recordsLoad,
                    builder: (context, data) {
                      final records = rowsOf(data, 'records');
                      return GpListBody(
                        onRefresh: _recordsLoad.load,
                        children: [
                          if (records.isEmpty)
                            GpEmptyState(
                              icon: GpIcons.list,
                              title: t.text('mobile.dns.no_records'),
                            )
                          else
                            GpGroup(
                              children: [
                                for (final r in records)
                                  GpListRow(
                                    title: '${r['type'].s} ${r['name'].s}',
                                    subtitle: [
                                      r['values'].strings.join(', '),
                                      'TTL ${r['ttl'].i ?? 0}',
                                      r['server'].os ?? r['owner'].s,
                                    ].where((v) => v.isNotEmpty).join(' · '),
                                    mono: true,
                                    tag: GpTag(label: r['state'].s),
                                    onMore: r['owner'].s == 'admin'
                                        ? () => unawaited(_deleteRecord(r))
                                        : null,
                                    moreLabel: r['name'].s,
                                  ),
                              ],
                            ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
