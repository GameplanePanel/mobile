import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/i18n/translator.dart';
import '../../core/validation/names.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/page.dart';
import '../session/session.dart';
import 'admin_common.dart';
import 'cluster_config.dart';
import 'nodes_page.dart';

export 'nodes_page.dart';

/// "Clusters" (role permission `cluster:read`): the registered clusters
/// with health (`GET /clusters`); Register cluster when the answer's
/// `canRegister` allows it (`POST /clusters` with name, display name and a
/// pasted kubeconfig). A cluster opens its page.
class ClustersPage extends StatelessWidget {
  const ClustersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return LoadedPage(
      title: t.text('mobile.clusters.title'),
      fetch: (c) => c.call('GET', '/clusters'),
      fab: (context, data, reload) => data?['canRegister'].b ?? false
          ? GpFab(
              label: t.text('mobile.clusters.register'),
              onPressed: () => unawaited(_register(context, reload)),
            )
          : null,
      builder: (context, data, reload) {
        final clusters = rowsOf(data);
        return GpListBody(
          onRefresh: reload,
          fab: data['canRegister'].b,
          children: [
            if (clusters.isEmpty)
              GpEmptyState(
                icon: GpIcons.server,
                title: t.text('mobile.clusters.empty.title'),
                body: t.text('mobile.clusters.empty.body'),
              )
            else
              GpGroup(
                children: [
                  for (final c in clusters)
                    GpListRow(
                      leading: const GpLeadingTile(icon: GpIcons.server),
                      title: c['displayName'].os?.isNotEmpty ?? false
                          ? c['displayName'].s
                          : c['name'].s,
                      subtitle: [
                        c['name'].s,
                        ?c['serverVersion'].os,
                      ].join(' · '),
                      tag: _healthTag(t, c),
                      chevron: true,
                      onPressed: () => unawaited(_open(context, c, reload)),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }

  Future<void> _open(
    BuildContext context,
    J c,
    Future<void> Function() reload,
  ) async {
    await pushScreen<void>(context, ClusterPage(cluster: c));
    await reload();
  }

  Future<void> _register(
    BuildContext context,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final name = TextEditingController();
    final display = TextEditingController();
    final kubeconfig = TextEditingController();
    try {
      final ok = await showFormSheet<bool>(
        context,
        title: t.text('mobile.clusters.register'),
        body: t.text('mobile.clusters.register_body'),
        submitLabel: t.text('mobile.clusters.register'),
        listen: [name, kubeconfig],
        canSubmit: () =>
            isDnsLabel(name.text) && kubeconfig.text.trim().isNotEmpty,
        fields: (context, refresh) => [
          GpTextField(
            label: t.text('mobile.clusters.name'),
            controller: name,
            placeholder: 'eu-west',
            helper: t.text('mobile.create.name_helper'),
          ),
          GpTextField(
            label: t.text('mobile.clusters.display_name'),
            controller: display,
            placeholder: 'EU West',
          ),
          GpTextField(
            label: t.text('mobile.clusters.kubeconfig'),
            controller: kubeconfig,
            placeholder: 'apiVersion: v1…',
            mono: true,
            maxLines: 8,
            minLines: 4,
          ),
        ],
        onSubmit: () async {
          await session.client.call(
            'POST',
            '/clusters',
            body: {
              'name': name.text.trim(),
              'displayName': display.text.trim().isEmpty
                  ? name.text.trim()
                  : display.text.trim(),
              'kubeconfig': kubeconfig.text,
            },
          );
          return true;
        },
      );
      if (ok == true && context.mounted) {
        showToast(context, t.text('mobile.clusters.registered'));
        await reload();
      }
    } finally {
      name.dispose();
      display.dispose();
      kubeconfig.dispose();
    }
  }
}

GpTag _healthTag(Translator t, J c) => switch (c['phase'].s) {
  'Healthy' => GpTag(
    label: t.text('mobile.clusters.healthy'),
    tone: GpTone.success,
  ),
  'Unhealthy' => GpTag(
    label: t.text('mobile.clusters.unhealthy'),
    tone: GpTone.danger,
  ),
  _ => GpTag(label: t.text('mobile.clusters.unknown')),
};

/// One cluster: Overview (connection, version, last check, a banner when
/// the panel cannot reach it), Nodes (from `GET /fleet/inventory`) and
/// Remove registration (`DELETE /clusters/{name}`, when its
/// `registrationActions` hold `cluster:remove`).
class ClusterPage extends StatefulWidget {
  const ClusterPage({required this.cluster, super.key});

  final J cluster;

  @override
  State<ClusterPage> createState() => _ClusterPageState();
}

class _ClusterPageState extends State<ClusterPage> {
  int _tab = 0;

  J get _c => widget.cluster;

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final name = _c['name'].s;
    return GpPage(
      title: _c['displayName'].os?.isNotEmpty ?? false
          ? _c['displayName'].s
          : name,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: GpSegmented(
              labels: [
                t.text('mobile.clusters.overview'),
                t.text('mobile.nodes.title'),
                t.text('mobile.clusters.configuration'),
              ],
              selected: _tab,
              onSelected: (i) => setState(() => _tab = i),
            ),
          ),
          Expanded(
            child: _tab == 0
                ? GpListBody(
                    top: 16,
                    children: [
                      if (_c['phase'].s == 'Unhealthy')
                        GpBanner(
                          kind: GpBannerKind.error,
                          title: t.text('mobile.clusters.unreachable'),
                          body: _c['message'].os,
                        ),
                      GpGroup(
                        children: [
                          GpInfoRow(
                            label: t.text('mobile.clusters.name'),
                            value: name,
                            mono: true,
                          ),
                          GpInfoRow(
                            label: t.text('mobile.clusters.health'),
                            value: _healthTag(t, _c).label,
                          ),
                          if (_c['serverVersion'].os != null)
                            GpInfoRow(
                              label: t.text('mobile.clusters.version'),
                              value: _c['serverVersion'].s,
                            ),
                          if (_c['controlPlaneNamespace'].os != null)
                            GpInfoRow(
                              label: t.text('mobile.clusters.namespace'),
                              value: _c['controlPlaneNamespace'].s,
                              mono: true,
                            ),
                          if (_c['lastCheckTime'].time != null)
                            GpInfoRow(
                              label: t.text('mobile.clusters.checked'),
                              value: formatWhen(t, _c['lastCheckTime'].time),
                            ),
                        ],
                      ),
                    ],
                  )
                : _tab == 1
                ? NodesList(cluster: name)
                : ClusterConfigTab(
                    cluster: _c,
                    onRemove: () => unawaited(_remove(context)),
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _remove(BuildContext context) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final name = _c['name'].s;
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.clusters.remove_title', args: {'name': name}),
      body: t.text('mobile.clusters.remove_body'),
      confirmLabel: t.text('mobile.clusters.remove'),
    );
    if (!ok || !context.mounted) return;
    final done = await runCall(
      context,
      () => session.client.call(
        'DELETE',
        '/clusters/${Uri.encodeComponent(name)}',
      ),
      success: t.text('mobile.clusters.removed', args: {'name': name}),
    );
    if (done && context.mounted) Navigator.of(context).pop<void>();
  }
}
