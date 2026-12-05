import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/messages.dart';
import '../../ui/theme/theme.dart';
import '../servers/server_item.dart';
import 'events_controller.dart';
import 'server_controller.dart';

/// The Overview tab: why it failed, the sleeping note, the join address,
/// players, CPU and memory, and the recent events (`events.view`).
class OverviewTab extends StatefulWidget {
  const OverviewTab({
    required this.controller,
    required this.events,
    required this.item,
    super.key,
  });

  final ServerController controller;
  final EventsController events;
  final ServerItem item;

  @override
  State<OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends State<OverviewTab> {
  Timer? _copiedTimer;
  bool _copied = false;

  @override
  void dispose() {
    _copiedTimer?.cancel();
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

  ServerState? _progressState;
  DateTime? _progressSince;

  /// When the server entered [state] (starting or stopping): the time of
  /// the action that led to it, else when this screen first saw it.
  DateTime _since(ServerState state, ServerController ctl) {
    if (_progressState != state || _progressSince == null) {
      _progressState = state;
      final at = ctl.lastActionAt;
      final recent = at != null && DateTime.now().difference(at).inMinutes < 10;
      _progressSince = recent ? at : DateTime.now();
    }
    return _progressSince!;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.controller, widget.events]),
    builder: (context, _) {
      final t = I18nScope.of(context);
      final ctl = widget.controller;
      final item = widget.item;
      final server = ctl.server;
      final state = server == null ? item.state : serverStateOf(server);
      final failure = server?.failureReason;
      final join = server?.joinEndpoint;
      final error = ctl.error;
      if (state != ServerState.starting && state != ServerState.stopping) {
        _progressState = null;
      }
      final children = <Widget>[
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
        if (state == ServerState.starting || state == ServerState.stopping)
          _ProgressCard(
            stopping: state == ServerState.stopping,
            since: _since(state, ctl),
          ),
        if (state == ServerState.sleeping)
          GpBanner(
            kind: GpBannerKind.info,
            title: context.t('mobile.server.sleeping.title'),
            body: context.t(
              ctl.can(ServerActions.powerWake)
                  ? 'mobile.server.sleeping.body_wake'
                  : 'mobile.server.sleeping.body',
            ),
          ),
        if (failure != null) _FailureCard(reason: failure),
        _JoinCard(
          address: join?.address,
          copied: _copied,
          onCopy: join == null ? null : () => unawaited(_copy(join.address)),
        ),
        _Stats(
          agent: server?.agent,
          playersMax: item.playersMax,
          players: item,
        ),
        if (ctl.can(ServerActions.eventsView))
          _EventsCard(events: widget.events),
      ];
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        itemCount: children.length,
        itemBuilder: (context, i) => children[i],
        separatorBuilder: (context, i) => const SizedBox(height: 16),
      );
    },
  );
}

class _EventsCard extends StatelessWidget {
  const _EventsCard({required this.events});

  final EventsController events;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = I18nScope.of(context);
    final list = events.events;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(GpSpace.cardRadius),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              context.t('mobile.events.title'),
              style: GpText.rowTitle.copyWith(color: c.foreground),
            ),
          ),
          const SizedBox(height: 12),
          if (!events.loaded)
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GpSkeleton(height: 14, width: 160),
                SizedBox(height: 14),
                GpSkeleton(height: 14, width: 120),
              ],
            )
          else if (events.failed && list.isEmpty)
            Text(
              context.t('mobile.events.failed'),
              style: GpText.caption.copyWith(color: c.muted),
            )
          else if (list.isEmpty)
            Text(
              context.t('mobile.events.empty'),
              style: GpText.caption.copyWith(color: c.muted),
            )
          else
            for (var i = 0; i < list.length; i++)
              EventRow(
                title: t.text(
                  'mobile.events.reason.${list[i].reason}',
                  fallback: list[i].reason,
                ),
                detail: list[i].message.isEmpty
                    ? whenText(t, list[i].time)
                    : '${whenText(t, list[i].time)} · ${list[i].message}',
                dot: eventTone(c, list[i]),
                last: i == list.length - 1,
              ),
        ],
      ),
    );
  }
}

/// Kubernetes event reasons that mean the server failed.
const Set<String> _failureReasons = {
  'BackOff',
  'Failed',
  'FailedMount',
  'FailedScheduling',
  'FailedCreate',
  'OOMKilled',
};

/// Dot colour of an event: green when the server started, red for a
/// failure, amber for another warning, grey otherwise.
Color eventTone(GpColors c, ServerEvent event) {
  if (event.warning) {
    return _failureReasons.contains(event.reason) ? c.danger : c.warning;
  }
  if (event.reason == 'Started') return c.success;
  return c.muted;
}

class EventRow extends StatelessWidget {
  const EventRow({
    required this.title,
    required this.detail,
    required this.dot,
    required this.last,
    super.key,
  });

  final String title;
  final String detail;
  final Color dot;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      label: '$title. $detail',
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 14,
              child: Column(
                children: [
                  const SizedBox(height: 5),
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dot,
                    ),
                  ),
                  if (!last)
                    Expanded(child: Container(width: 2, color: c.border)),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: last ? 0 : 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      title,
                      style: GpText.rowTitle.copyWith(
                        color: c.foreground,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: GpText.caption.copyWith(color: c.muted),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Starting…" or "Stopping…" while the server changes state: the seconds
/// since, a line on what happens and a moving bar.
class _ProgressCard extends StatefulWidget {
  const _ProgressCard({required this.stopping, required this.since});

  final bool stopping;
  final DateTime since;

  @override
  State<_ProgressCard> createState() => _ProgressCardState();
}

class _ProgressCardState extends State<_ProgressCard> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final seconds = DateTime.now().difference(widget.since).inSeconds;
    final elapsed = seconds < 60
        ? context.t('mobile.server.progress.seconds', {
            'n': seconds < 0 ? 0 : seconds,
          })
        : context.t('mobile.server.progress.minutes', {'n': seconds ~/ 60});
    final key = widget.stopping ? 'stopping' : 'starting';
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: c.warningSoft,
          borderRadius: BorderRadius.circular(GpSpace.cardRadius),
          border: Border.all(color: c.warning),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                GpSpin(
                  child: GpIcon(
                    GpIcons.refresh,
                    color: c.warningSoftForeground,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.t('mobile.server.progress.$key'),
                    style: GpText.bannerTitle.copyWith(
                      color: c.warningSoftForeground,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  elapsed,
                  style: GpText.small.copyWith(color: c.warningSoftForeground),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              context.t('mobile.server.progress.${key}_body'),
              style: GpText.caption.copyWith(color: c.foreground),
            ),
            const SizedBox(height: 10),
            GpProgressBar(color: c.warning),
          ],
        ),
      ),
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
    final tiles = <Widget>[
      _StatTile(
        icon: GpIcons.users,
        label: context.t('mobile.server.players'),
        value: playersText(online, max),
        sub: context.t('mobile.server.players_online'),
      ),
      _StatTile(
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
        barColor: gaugeColor(c, cpuPct ?? 0),
      ),
      _StatTile(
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
        barColor: gaugeColor(c, memPct ?? 0),
      ),
    ];
    // At 130 % text the tiles stack ("Server — Large text").
    if (GpServerRow.largeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            tiles[i],
          ],
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(child: tiles[i]),
          ],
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
