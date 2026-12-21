part of 'dns_page.dart';

/// "DNS zones" (`*` cluster-wide): the domains server names are published
/// under, with kind, cluster and state. The zones of every cluster where
/// the user holds `*` are listed (`GET /dns/zones?cluster=` per cluster,
/// each row taking the cluster asked); a cluster answering `404` or `501`
/// has no DNS part, and when every cluster does the page says DNS is not
/// installed. A zone opens its page; Add zone ([AddDnsZonePage]) connects
/// one at a provider or hosts it here.
class DnsZonesPage extends StatelessWidget {
  const DnsZonesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final perms = SessionScope.of(context).perms;
    return LoadedPage(
      title: t.text('mobile.dns.title'),
      fetch: (c) => _loadZones(c, perms),
      fab: (context, data, reload) =>
          data == null || data['notEnabled'].b || rowsOf(data).isEmpty
          ? null
          : GpFab(
              icon: GpIcons.plus,
              label: t.text('mobile.dns.add'),
              onPressed: () => unawaited(_add(context, reload)),
            ),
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
        final failed = data['failed'].strings;
        final warning = failed.isEmpty
            ? null
            : GpBanner(
                kind: GpBannerKind.warning,
                title: t.text(
                  'mobile.dns.clusters_failed',
                  args: {'list': failed.join(', ')},
                ),
              );
        if (zones.isEmpty) {
          return GpListBody(
            top: 16,
            onRefresh: reload,
            children: [
              ?warning,
              GpEmptyState(
                icon: GpIcons.globe,
                title: t.text('mobile.dns.empty.title'),
                body: t.text('mobile.dns.empty.body'),
                actionLabel: t.text('mobile.dns.add'),
                onAction: () => unawaited(_add(context, reload)),
              ),
            ],
          );
        }
        return GpListBody(
          fab: true,
          onRefresh: reload,
          children: [
            ?warning,
            GpGroup(
              children: [
                for (final z in zones)
                  GpListRow(
                    leading: const GpLeadingTile(icon: GpIcons.globe),
                    title: z['zone'].os ?? z['name'].s,
                    subtitle: [
                      _kindText(t, z),
                      ?z['provider'].os,
                      z['cluster'].s,
                    ].where((v) => v.isNotEmpty).join(' · '),
                    tag: _stateTag(t, z),
                    chevron: true,
                    onPressed: () => unawaited(_open(context, z, reload)),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  /// The zones of every cluster the user may manage DNS on, as one list
  /// (`items`), with the clusters that failed (`failed`), or
  /// `notEnabled` when no cluster has the DNS part.
  static Future<J> _loadZones(PanelClient c, Perms perms) async {
    var clusters = <String>['local'];
    try {
      clusters = [
        for (final x in rowsOf(await c.call('GET', '/clusters')))
          if (perms.inScope('*', cluster: x['name'].s)) x['name'].s,
      ];
    } on ApiError {
      // Only the panel's own cluster is asked.
    }
    final items = <Object?>[];
    final failed = <String>[];
    var disabled = 0;
    ApiError? firstError;
    Future<void> one(String cluster) async {
      try {
        final answer = await c.call(
          'GET',
          '/dns/zones',
          query: {'cluster': cluster},
        );
        for (final z in rowsOf(answer)) {
          // The cluster of a row is the one that was asked.
          items.add({...z.copy()! as Map<String, Object?>, 'cluster': cluster});
        }
      } on ApiError catch (e) {
        if (e.status == 404 || e.status == 501) {
          disabled++;
        } else {
          firstError ??= e;
          failed.add(cluster);
        }
      }
    }

    await Future.wait([for (final cluster in clusters) one(cluster)]);
    if (clusters.isNotEmpty && disabled == clusters.length) {
      return const J({'notEnabled': true});
    }
    final error = firstError;
    if (error != null && failed.length + disabled == clusters.length) {
      throw error;
    }
    return J({'items': items, 'failed': failed});
  }

  Future<void> _add(
    BuildContext context,
    Future<void> Function() reload,
  ) async {
    await pushScreen<void>(context, const AddDnsZonePage());
    await reload();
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
