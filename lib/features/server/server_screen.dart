import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/storage/panel_connection.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/messages.dart';
import '../../ui/theme/theme.dart';
import '../panels/panels_scope.dart';
import '../servers/server_item.dart';
import 'server_controller.dart';

/// "Server" (`Screen / Server` in `mobile.fig`): state, join address,
/// players, CPU and memory, why it failed, and start / stop / restart when
/// the panel allows them.
class ServerScreen extends StatefulWidget {
  const ServerScreen({
    required this.connection,
    required this.item,
    this.offline = false,
    this.fetchedAt,
    super.key,
  });

  final PanelConnection connection;
  final ServerItem item;

  /// The list was the last known one when this screen was opened.
  final bool offline;
  final DateTime? fetchedAt;

  @override
  State<ServerScreen> createState() => _ServerScreenState();
}

class _ServerScreenState extends State<ServerScreen> {
  late final ServerController _controller;
  late final AppLifecycleListener _lifecycle;
  Timer? _copiedTimer;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    final panels = PanelsScope.read(context);
    _controller = ServerController(
      panels: panels,
      client: panels.clientFor(widget.connection),
      panelId: widget.connection.panelId,
      item: widget.item,
      offline: widget.offline,
      fetchedAt: widget.fetchedAt,
    );
    _lifecycle = AppLifecycleListener(
      onResume: _controller.resume,
      onHide: _controller.pause,
    );
    _controller.resume();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _copiedTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _copy(String address) async {
    await Clipboard.setData(ClipboardData(text: address));
    if (!mounted) return;
    setState(() => _copied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _confirmAndRun(PowerAction action) async {
    final name = widget.item.name;
    final players = _controller.server?.agent?.playersOnline;
    if (action != PowerAction.start) {
      final stop = action == PowerAction.stop;
      final key = stop ? 'stop' : 'restart';
      final ok = await showConfirmSheet(
        context,
        title: context.t('mobile.server.confirm_$key.title', {'name': name}),
        body: players == null
            ? context.t('mobile.server.confirm_$key.body_unknown')
            : context.t('mobile.server.confirm_$key.body', {'n': players}),
        confirmLabel: context.t('mobile.server.confirm_$key.action'),
        confirmKind: stop ? GpButtonKind.danger : GpButtonKind.primary,
      );
      if (!ok || !mounted) return;
    }
    await _controller.run(action);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) => GpScreen(
      topBar: GpTopBar.compact(
        leading: GpBarAction(
          icon: GpIcons.back,
          label: context.t('mobile.common.back'),
          onPressed: () => unawaited(Navigator.of(context).maybePop<void>()),
        ),
      ),
      body: _body(context),
      bottomBar: _bottom(context),
    ),
  );

  Widget _body(BuildContext context) {
    final c = context.colors;
    final t = I18nScope.of(context);
    final ctl = _controller;
    final item = widget.item;
    final server = ctl.server;
    final state = server == null ? item.state : serverStateOf(server);
    final game = server == null ? item.game : gameLabel(server.templateName);
    final agent = server?.agent;
    final failure = server?.failureReason;
    final join = server?.joinEndpoint;
    final error = ctl.error;
    final children = <Widget>[
      // Header: game tile, name, state chip, game and cluster.
      Row(
        children: [
          GpGameTile(
            initials: initialsOf(game, item.name),
            size: 56,
            radius: 16,
            textStyle: GpText.sheetTitle.copyWith(fontSize: 18),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    item.name,
                    style: GpText.serverName.copyWith(color: c.foreground),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    GpStateChip(state: state),
                    Text(
                      game.isEmpty
                          ? item.cluster
                          : context.t('mobile.server.subtitle', {
                              'game': game,
                              'cluster': item.cluster,
                            }),
                      style: GpText.caption.copyWith(color: c.muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      if (ctl.gone)
        GpBanner(
          kind: GpBannerKind.error,
          title: context.t('mobile.error.server_not_found'),
        ),
      if (ctl.offline)
        GpBanner(
          kind: GpBannerKind.info,
          title: context.t('mobile.server.offline.title'),
          body: ctl.fetchedAt == null
              ? context.t('mobile.server.offline.body_no_time')
              : context.t('mobile.server.offline.body', {
                  'updated': updatedAgo(t, ctl.fetchedAt!),
                }),
        ),
      if (error != null)
        Builder(
          builder: (context) {
            final text = panelErrorText(t, error);
            return GpBanner(
              kind: GpBannerKind.error,
              title: text.title,
              body: text.body,
            );
          },
        ),
      if (failure != null) _FailureCard(reason: failure),
      _JoinCard(
        address: join?.address,
        copied: _copied,
        onCopy: join == null ? null : () => unawaited(_copy(join.address)),
      ),
      _Stats(agent: agent, playersMax: item.playersMax, players: item),
    ];
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      itemCount: children.length,
      itemBuilder: (context, i) => children[i],
      separatorBuilder: (context, i) => const SizedBox(height: 16),
    );
  }

  Widget? _bottom(BuildContext context) {
    final ctl = _controller;
    if (!ctl.accessLoaded || ctl.gone) return null;
    final buttons = <Widget>[
      if (ctl.can(ServerActions.powerStart))
        _powerButton(context, PowerAction.start, GpButtonKind.primary),
      if (ctl.can(ServerActions.powerRestart))
        _powerButton(context, PowerAction.restart, GpButtonKind.secondary),
      if (ctl.can(ServerActions.powerStop))
        _powerButton(context, PowerAction.stop, GpButtonKind.danger),
    ];
    if (buttons.isEmpty) return const _ReadOnlyNote();
    return GpActionBar(separator: true, children: buttons);
  }

  Widget _powerButton(
    BuildContext context,
    PowerAction action,
    GpButtonKind kind,
  ) {
    final ctl = _controller;
    final disabled =
        ctl.offline ||
        ctl.refreshFailed ||
        (ctl.running != null && ctl.running != action);
    return GpButton(
      label: context.t('mobile.server.${action.name}'),
      kind: kind,
      busy: ctl.running == action,
      onPressed: disabled ? null : () => unawaited(_confirmAndRun(action)),
    );
  }
}

class _FailureCard extends StatelessWidget {
  const _FailureCard({required this.reason});

  final String reason;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.dangerSoft,
        borderRadius: BorderRadius.circular(GpSpace.cardRadius),
        border: Border.all(color: c.danger),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GpIcon(GpIcons.alert, color: c.dangerSoftForeground, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.t('mobile.server.failed_title'),
                  style: GpText.bannerTitle.copyWith(
                    color: c.dangerSoftForeground,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(reason, style: GpText.caption.copyWith(color: c.foreground)),
        ],
      ),
    );
  }
}

class _JoinCard extends StatelessWidget {
  const _JoinCard({
    required this.address,
    required this.copied,
    required this.onCopy,
  });

  final String? address;
  final bool copied;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.t('mobile.server.join_address'),
                  style: GpText.chip.copyWith(color: c.muted),
                ),
                const SizedBox(height: 2),
                Text(
                  address ?? context.t('mobile.server.join_address_none'),
                  style: address == null
                      ? GpText.body.copyWith(color: c.muted)
                      : GpText.mono.copyWith(color: c.foreground),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (address != null)
            GpIconButton(
              icon: copied ? GpIcons.check : GpIcons.copy,
              color: copied ? c.success : null,
              label: context.t(
                copied ? 'mobile.server.copied' : 'mobile.server.copy',
              ),
              onPressed: onCopy,
            ),
        ],
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({
    required this.agent,
    required this.playersMax,
    required this.players,
  });

  final GameServerAgent? agent;
  final int? playersMax;
  final ServerItem players;

  static String _decimal(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final a = agent;
    final online =
        a?.playersOnline ?? (a == null ? players.playersOnline : null);
    final max = a?.playersMax ?? playersMax;

    final cpu = a?.cpuMillicores;
    final cpuLimit = a?.cpuLimitMillicores;
    final cpuPct = cpu != null && cpuLimit != null && cpuLimit > 0
        ? (cpu / cpuLimit).clamp(0.0, 1.0)
        : null;

    final mem = a?.memoryBytes;
    final memLimit = a?.memoryLimitBytes;
    final memPct = mem != null && memLimit != null && memLimit > 0
        ? (mem / memLimit).clamp(0.0, 1.0)
        : null;
    const gb = 1024 * 1024 * 1024;

    final c = context.colors;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _StatTile(
              icon: GpIcons.users,
              label: context.t('mobile.server.players'),
              value: playersText(online, max),
              sub: context.t('mobile.server.players_online'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatTile(
              icon: GpIcons.cpu,
              label: context.t('mobile.server.cpu'),
              value: cpuPct == null ? '–' : '${(cpuPct * 100).round()}%',
              sub: cpu == null || cpuLimit == null
                  ? '–'
                  : context.t('mobile.server.cpu_sub', {
                      'used': _decimal(cpu / 1000),
                      'total': _decimal(cpuLimit / 1000),
                    }),
              fraction: cpuPct ?? 0,
              barColor: c.accent,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatTile(
              icon: GpIcons.memory,
              label: context.t('mobile.server.memory'),
              value: memPct == null ? '–' : '${(memPct * 100).round()}%',
              sub: mem == null || memLimit == null
                  ? '–'
                  : context.t('mobile.server.memory_sub', {
                      'used': _decimal(mem / gb),
                      'total': _decimal(memLimit / gb),
                    }),
              fraction: memPct ?? 0,
              barColor: c.sleep,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    this.fraction,
    this.barColor,
  });

  final GpIcons icon;
  final String label;
  final String value;
  final String sub;

  /// Fill of the bar from 0 to 1; no bar when null.
  final double? fraction;
  final Color? barColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final f = fraction;
    return Semantics(
      container: true,
      label: context.t('mobile.server.stat_label', {
        'label': label,
        'value': value,
        'sub': sub,
      }),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(GpSpace.cardRadius),
          border: Border.all(color: c.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                GpIcon(icon, color: c.muted, size: 16),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GpText.chip.copyWith(color: c.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(value, style: GpText.statValue.copyWith(color: c.foreground)),
            const SizedBox(height: 6),
            Text(sub, style: GpText.tiny.copyWith(color: c.muted)),
            if (f != null) ...[
              const SizedBox(height: 6),
              Container(
                height: 6,
                decoration: BoxDecoration(
                  color: c.defaultFill,
                  borderRadius: BorderRadius.circular(3),
                ),
                alignment: AlignmentDirectional.centerStart,
                child: FractionallySizedBox(
                  widthFactor: f < 0.03 ? 0.03 : f,
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: barColor,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReadOnlyNote extends StatelessWidget {
  const _ReadOnlyNote();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.separator)),
      ),
      padding: EdgeInsets.fromLTRB(24, 16, 24, 16 + bottom),
      child: Row(
        children: [
          GpIcon(GpIcons.eye, color: c.muted, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.t('mobile.server.read_only'),
              style: GpText.caption.copyWith(color: c.muted),
            ),
          ),
        ],
      ),
    );
  }
}
