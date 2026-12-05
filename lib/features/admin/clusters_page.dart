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
            RegExp(r'^[a-z0-9]([-a-z0-9]*[a-z0-9])?$').hasMatch(name.text) &&
            kubeconfig.text.trim().isNotEmpty,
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
    final canRemove = _c['registrationActions'].strings.contains(
      'cluster:remove',
    );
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
                      if (canRemove && name != 'local')
                        GpButton(
                          label: t.text('mobile.clusters.remove'),
                          kind: GpButtonKind.danger,
                          onPressed: () => unawaited(_remove(context)),
                        ),
                    ],
                  )
                : NodesList(cluster: name),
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

/// "Nodes" (role permission `cluster:read`): the machines of every
/// cluster the user can see (`GET /fleet/inventory`), ready count and a
/// card per node with CPU and memory, a Not ready filter, and Add node
/// (`POST /cluster/nodes:join` on the panel's own cluster, `cluster:manage`)
/// which shows the join command with Copy.
class NodesPage extends StatelessWidget {
  const NodesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final manage = SessionScope.of(context).perms.global('cluster:manage');
    return GpPage(
      title: t.text('mobile.nodes.title'),
      fab: manage
          ? GpFab(
              label: t.text('mobile.nodes.add'),
              onPressed: () => unawaited(_join(context)),
            )
          : null,
      body: const NodesList(),
    );
  }

  Future<void> _join(BuildContext context) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    J answer;
    try {
      answer = await session.client.call('POST', '/cluster/nodes:join');
    } on ApiError catch (e) {
      await session.handle(e);
      if (!context.mounted) return;
      if (e.status == 403 || e.status == 501 || e.status == 409) {
        showToast(context, t.text('mobile.nodes.ops_off'), error: true);
      } else {
        showErrorToast(context, e);
      }
      return;
    } on PanelException catch (e) {
      await session.handle(e);
      if (context.mounted && e is! SignedOut) showErrorToast(context, e);
      return;
    }
    if (!context.mounted) return;
    final command = answer['command'].s;
    await showGpSheet<void>(
      context,
      builder: (context) => GpScrollSheet(
        title: t.text('mobile.nodes.join_title'),
        body: t.text(
          'mobile.nodes.join_body',
          args: {'when': formatWhen(t, answer['expiresAt'].time)},
        ),
        children: [
          GpCodeBlock(
            text: command,
            copyLabel: t.text('mobile.nodes.copy'),
            onCopied: () => copyText(context, command),
          ),
        ],
      ),
    );
  }
}

/// The node cards of every cluster, or of [cluster].
class NodesList extends StatefulWidget {
  const NodesList({this.cluster, super.key});

  final String? cluster;

  @override
  State<NodesList> createState() => _NodesListState();
}

class _NodesListState extends State<NodesList> {
  Loadable<J>? _data;
  bool _notReady = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_data == null) {
      final session = SessionScope.read(context);
      _data = Loadable<J>(
        () => session.client.call('GET', '/fleet/inventory'),
        session: session,
      );
      unawaited(_data!.load());
    }
  }

  @override
  void dispose() {
    _data?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return LoadView<J>(
      loadable: _data!,
      builder: (context, data) {
        final nodes = <(String, J)>[
          for (final c in data.items)
            if (widget.cluster == null || c['cluster'].s == widget.cluster)
              for (final n in c.at('view.nodes').list) (c['cluster'].s, n),
        ];
        final ready = nodes.where((n) => n.$2['status'].s == 'Ready').length;
        final shown = [
          for (final n in nodes)
            if (!_notReady || n.$2['status'].s != 'Ready') n,
        ];
        return GpListBody(
          onRefresh: _data!.load,
          fab: widget.cluster == null,
          children: [
            Text(
              t.text(
                'mobile.nodes.ready_count',
                args: {'n': ready, 'total': nodes.length},
              ),
            ),
            GpChipRow(
              children: [
                GpChip(
                  label: t.text('mobile.modules.state.all'),
                  selected: !_notReady,
                  onPressed: () => setState(() => _notReady = false),
                ),
                GpChip(
                  label: t.text('mobile.home.not_ready'),
                  selected: _notReady,
                  onPressed: () => setState(() => _notReady = true),
                ),
              ],
            ),
            if (shown.isEmpty)
              GpEmptyState(
                icon: GpIcons.hardDrive,
                title: t.text('mobile.nodes.empty'),
              )
            else
              for (final (cluster, n) in shown) _card(context, cluster, n),
          ],
        );
      },
    );
  }

  Widget _card(BuildContext context, String cluster, J n) {
    final t = I18nScope.of(context);
    final ok = n['status'].s == 'Ready';
    final cpuCap = n.at('cpu.capacity').d;
    final cpuUsed = n.at('cpu.used').d;
    final memCap = n.at('memory.capacity').d;
    final memUsed = n.at('memory.used').d;
    return GpSectionCard(
      title: n['name'].s,
      trailing: GpTag(
        label: ok
            ? t.text('mobile.nodes.ready')
            : t.text('mobile.home.not_ready'),
        tone: ok ? GpTone.success : GpTone.warning,
      ),
      children: [
        Text(
          [
            cluster,
            ...n['roles'].strings,
            if (n['startedAt'].time != null)
              t.text(
                'mobile.nodes.up_since',
                args: {'when': formatWhen(t, n['startedAt'].time)},
              ),
          ].join(' · '),
        ),
        if (cpuCap != null)
          GpMeter(
            label: t.text('mobile.create.cpu'),
            value: cpuUsed == null
                ? formatCores((cpuCap * 1000).round())
                : '${formatCores((cpuUsed * 1000).round())} / '
                      '${formatCores((cpuCap * 1000).round())}',
            fraction: cpuUsed == null || cpuCap == 0 ? null : cpuUsed / cpuCap,
          ),
        if (memCap != null)
          GpMeter(
            label: t.text('mobile.create.memory'),
            value: memUsed == null
                ? formatBytes(memCap)
                : '${formatBytes(memUsed)} / ${formatBytes(memCap)}',
            fraction: memUsed == null || memCap == 0 ? null : memUsed / memCap,
          ),
      ],
    );
  }
}
