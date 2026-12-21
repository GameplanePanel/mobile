import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../session/session.dart';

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
            sensitive: true,
            onCopied: () =>
                showToast(context, t.text('mobile.common.copied_secret')),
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
