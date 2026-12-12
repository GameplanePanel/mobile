import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/i18n/translator.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../../ui/theme/theme.dart';
import '../audit/audit_text.dart';
import '../servers/server_item.dart';
import '../session/session.dart';
import 'home_controller.dart';
import 'home_shell.dart';

/// "Home" (`Screen / Home` in `mobile.fig`): what needs attention, the
/// servers running, players online, nodes and backups, the clusters'
/// resources, then the recent backups and the recent activity. Each card
/// shows only with its right; the server numbers come from the shell's
/// list.
class HomePane extends StatefulWidget {
  const HomePane({required this.active, this.wide = false, super.key});

  /// The tab is on show (it refreshes only then).
  final bool active;
  final bool wide;

  @override
  State<HomePane> createState() => _HomePaneState();
}

class _HomePaneState extends State<HomePane> {
  HomeController? _home;
  PanelSession? _session;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = SessionScope.of(context);
    if (!identical(session, _session)) {
      _session = session;
      _home?.dispose();
      _home = HomeController(session: session);
    }
    if (widget.active && session.perms.known) {
      unawaited(_home!.refreshIfOld());
    }
  }

  @override
  void didUpdateWidget(HomePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      unawaited(_home?.refreshIfOld());
    }
  }

  @override
  void dispose() {
    _home?.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final shell = ShellScope.maybeOf(context);
    final session = _session;
    await Future.wait([
      ?_home?.refresh(),
      ?shell?.servers.refresh(),
      if (session != null && !session.perms.known) session.loadUser(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final home = _home!;
    final shell = ShellScope.maybeOf(context);
    final role = session.user?.role ?? '';
    final subtitle = role.isEmpty || role.startsWith('@')
        ? session.host
        : '${session.host} · $role';
    return GpPage(
      large: true,
      back: false,
      title: context.t('mobile.home.title'),
      subtitle: subtitle,
      body: ListenableBuilder(
        listenable: Listenable.merge([home, ?shell?.servers]),
        builder: (context, _) => GpListBody(
          onRefresh: _refresh,
          children: _children(context, home, shell),
        ),
      ),
    );
  }

  List<Widget> _children(
    BuildContext context,
    HomeController home,
    ShellScope? shell,
  ) {
    final t = I18nScope.of(context);
    final c = context.colors;
    final servers = shell?.servers;
    final items = servers?.items ?? const <ServerItem>[];
    final serversLoading = servers?.loading ?? true;
    final offline = (servers?.offline ?? false) || home.offline;
    final error = servers?.error ?? home.error;

    final failed = items.where((s) => s.state == ServerState.failed).toList();
    final running = items.where((s) => s.state == ServerState.running).length;
    final players = items.fold<int>(0, (n, s) => n + (s.playersOnline ?? 0));
    final slots = items.fold<int>(0, (n, s) => n + (s.playersMax ?? 0));

    final inventory = home.inventory.data?.items ?? const <J>[];
    final notReady = <(String, String)>[];
    var nodesReady = 0;
    var nodesTotal = 0;
    double cpuUsed = 0, cpuCap = 0, memUsed = 0, memCap = 0;
    double diskUsed = 0, diskCap = 0;
    for (final cluster in inventory) {
      final name = cluster['cluster'].s;
      for (final node in cluster.at('view.nodes').list) {
        nodesTotal++;
        // CPU and memory live on each node ({used?, capacity?}); the
        // cluster's `stats` only carries storage.
        cpuUsed += node.at('cpu.used').d ?? 0;
        cpuCap += node.at('cpu.capacity').d ?? 0;
        memUsed += node.at('memory.used').d ?? 0;
        memCap += node.at('memory.capacity').d ?? 0;
        if (node['status'].s == 'Ready') {
          nodesReady++;
        } else {
          notReady.add((node['name'].s, name));
        }
      }
      final stats = cluster['stats'];
      diskUsed += stats['usedStorageBytes'].d ?? 0;
      diskCap += stats['totalStorageBytes'].d ?? 0;
    }
    final unreachable = servers?.unreachableClusters ?? const <String>[];

    final backupRows = [...home.backups.data?.items ?? const <J>[]]
      ..sort((a, b) => _backupTime(b).compareTo(_backupTime(a)));
    final lastDone = backupRows
        .where((b) => b.at('resource.status.phase').s == 'Succeeded')
        .map((b) => b.at('resource.status.completionTime').time)
        .nonNulls
        .firstOrNull;

    final attention = <Widget>[
      for (final s in failed.take(5))
        GpListRow(
          leading: GpLeadingTile(initials: s.initials, tone: GpTone.danger),
          title: s.name,
          subtitle: _failedLine(t, s),
          // The full reason is on the server's Overview, one tap away.
          subtitleMaxLines: 2,
          tag: GpTag(label: t.text('mobile.state.failed'), tone: GpTone.danger),
          chevron: true,
          onPressed: shell == null ? null : () => shell.openServer(s),
        ),
      for (final (node, cluster) in notReady.take(5))
        GpListRow(
          leading: const GpLeadingTile(icon: GpIcons.hardDrive),
          title: t.text(
            'mobile.home.node_title',
            args: {'node': node, 'cluster': cluster},
          ),
          subtitle: t.text('mobile.home.node_not_ready'),
          tag: GpTag(
            label: t.text('mobile.home.not_ready'),
            tone: GpTone.warning,
          ),
        ),
      for (final cluster in unreachable)
        GpListRow(
          leading: const GpLeadingTile(icon: GpIcons.network),
          title: cluster,
          subtitle: t.text('mobile.home.cluster_unreachable'),
          tag: GpTag(
            label: t.text('mobile.home.unreachable'),
            tone: GpTone.warning,
          ),
        ),
    ];

    final firstLoad =
        serversLoading &&
        (!home.canInventory || home.inventory.firstLoad) &&
        (!home.canBackups || home.backups.firstLoad);

    Widget pair(Widget a, Widget? b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: 12),
        Expanded(child: b ?? const SizedBox.shrink()),
      ],
    );

    final serversTile = GpMetricTile(
      label: t.text('mobile.home.servers_running'),
      value: '$running',
      sub: failed.isEmpty
          ? t.text('mobile.home.of_total', args: {'n': items.length})
          : t.text(
              'mobile.home.of_total_failed',
              args: {'n': items.length, 'failed': failed.length},
            ),
      loading: serversLoading && items.isEmpty,
      onPressed: shell == null ? null : () => shell.selectTab(RootTab.servers),
    );
    final playersTile = GpMetricTile(
      label: t.text('mobile.home.players_online'),
      value: '$players',
      sub: slots > 0 ? t.text('mobile.home.slots', args: {'n': slots}) : null,
      loading: serversLoading && items.isEmpty,
    );
    final nodesTile = home.canInventory
        ? GpMetricTile(
            label: t.text('mobile.home.nodes_ready'),
            value: '$nodesReady/$nodesTotal',
            sub: t.text('mobile.home.clusters', args: {'n': inventory.length}),
            loading: home.inventory.firstLoad,
          )
        : null;
    final backupsTile = home.canBackups
        ? GpMetricTile(
            label: t.text('mobile.home.backups'),
            value: '${backupRows.length}',
            sub: lastDone == null
                ? null
                : t.text(
                    'mobile.home.last_backup',
                    args: {'when': whenText(t, lastDone)},
                  ),
            loading: home.backups.firstLoad,
            onPressed: shell == null
                ? null
                : () => shell.selectTab(RootTab.backups),
          )
        : null;
    final tiles = <Widget>[serversTile, playersTile, ?nodesTile, ?backupsTile];
    final activity = home.activity.data?.list.take(5).toList() ?? const <J>[];

    final left = <Widget>[
      if (offline)
        GpBanner(
          kind: GpBannerKind.info,
          icon: GpIcons.offline,
          title: t.text('mobile.home.offline.title'),
          body: t.text('mobile.home.offline.body'),
        )
      else if (error != null)
        GpErrorBanner(error: error),
      if (!firstLoad)
        if (attention.isEmpty)
          GpCard(
            child: Row(
              children: [
                GpIcon(GpIcons.checkCircle, color: c.success),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    t.text('mobile.home.all_healthy'),
                    style: GpText.body.copyWith(color: c.foreground),
                  ),
                ),
              ],
            ),
          )
        else
          GpSectionCard(
            title: t.text('mobile.home.needs_attention'),
            children: attention,
          ),
      if (widget.wide)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(child: tiles[i]),
            ],
          ],
        )
      else ...[
        pair(tiles[0], tiles[1]),
        if (tiles.length > 2)
          pair(tiles[2], tiles.length > 3 ? tiles[3] : null),
      ],
      if (home.canInventory && inventory.isNotEmpty)
        GpSectionCard(
          title: t.text('mobile.home.cluster_resources'),
          children: [
            GpMeter(
              label: t.text('mobile.home.cpu'),
              value: t.text(
                'mobile.home.cores_of',
                args: {'used': _num(cpuUsed), 'total': _num(cpuCap)},
              ),
              fraction: cpuCap > 0 ? cpuUsed / cpuCap : null,
            ),
            const SizedBox(height: 16),
            GpMeter(
              label: t.text('mobile.home.memory'),
              value: t.text(
                'mobile.home.of',
                args: {
                  'used': formatBytes(memUsed),
                  'total': formatBytes(memCap),
                },
              ),
              fraction: memCap > 0 ? memUsed / memCap : null,
            ),
            const SizedBox(height: 16),
            GpMeter(
              label: t.text('mobile.home.storage'),
              value: diskCap > 0
                  ? t.text(
                      'mobile.home.of',
                      args: {
                        'used': formatBytes(diskUsed),
                        'total': formatBytes(diskCap),
                      },
                    )
                  : '–',
              fraction: diskCap > 0 ? diskUsed / diskCap : null,
            ),
            const SizedBox(height: 8),
          ],
        ),
    ];
    final right = <Widget>[
      if (home.canBackups && backupRows.isNotEmpty)
        GpSectionCard(
          title: t.text('mobile.home.recent_backups'),
          children: [
            for (final b in backupRows.take(3)) _backupRow(context, b),
          ],
        ),
      if (home.canActivity && activity.isNotEmpty)
        GpSectionCard(
          title: t.text('mobile.home.recent_activity'),
          children: [
            for (final (i, e) in activity.indexed)
              GpTimelineRow(
                title: auditSentence(t, e),
                subtitle: formatWhen(t, e['ts'].time),
                tone: switch (auditTone(e)) {
                  AuditTone.success => GpTone.success,
                  AuditTone.warning => GpTone.warning,
                  AuditTone.neutral => GpTone.neutral,
                },
                last: i == activity.length - 1,
              ),
          ],
        ),
    ];
    if (!widget.wide || right.isEmpty) return [...left, ...right];
    // Tablet: two columns, the state of the fleet left, recent backups and
    // activity right.
    Widget column(List<Widget> children) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, w) in children.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          w,
        ],
      ],
    );
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 4, child: column(left)),
          const SizedBox(width: 24),
          Expanded(flex: 4, child: column(right)),
        ],
      ),
    ];
  }

  String _failedLine(Translator t, ServerItem s) {
    final reason = s.server?.failureReason;
    final state = t.text('mobile.state.failed');
    return reason == null || reason.isEmpty ? state : '$state · $reason';
  }

  static DateTime _backupTime(J b) =>
      b.at('resource.status.startTime').time ??
      b.at('resource.metadata.creationTimestamp').time ??
      DateTime.fromMillisecondsSinceEpoch(0);

  Widget _backupRow(BuildContext context, J b) {
    final t = I18nScope.of(context);
    final server =
        b.at('resource.spec.serverRef.name').os ?? b.at('target.name').s;
    final phase = b.at('resource.status.phase').s;
    final when = b.at('resource.status.completionTime').time ?? _backupTime(b);
    final size = b.at('resource.status.size').os;
    final (label, tone) = backupPhase(t, phase);
    final at = whenText(t, when);
    return GpListRow(
      leading: GpLeadingTile(
        initials: initialsFor(server),
        tone: GpTone.accent,
      ),
      title: server,
      subtitle: phase == 'Succeeded' && size != null && size.isNotEmpty
          ? '$at · ${sizeText(size)}'
          : at,
      tag: GpTag(label: label, tone: tone),
    );
  }

  static String _num(double v) => v >= 10
      ? v.round().toString()
      : v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
}

/// The label and tone of a backup's phase: Done, Failed or Running.
(String, GpTone) backupPhase(Translator t, String phase) => switch (phase) {
  'Succeeded' => (t.text('mobile.backup.phase.done'), GpTone.success),
  'Failed' => (t.text('mobile.backup.phase.failed'), GpTone.danger),
  'Pending' => (t.text('mobile.backup.phase.pending'), GpTone.neutral),
  _ => (t.text('mobile.backup.phase.running'), GpTone.accent),
};
