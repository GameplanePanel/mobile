import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/storage/panel_connection.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/messages.dart';
import '../../ui/theme/theme.dart';
import 'filter_sheet.dart';
import 'server_item.dart';
import 'servers_controller.dart';
import 'servers_filters.dart';

/// "Servers" (`Screen / Servers` in `mobile.fig`): every server the user may
/// see on the current panel, with search, state, cluster and game filters
/// and pull to refresh. It shows the list of [controller]; the shell owns
/// the controller so the list survives a change of layout.
class ServersPane extends StatefulWidget {
  const ServersPane({
    required this.controller,
    required this.connection,
    required this.onOpen,
    this.selected,
    super.key,
  });

  final ServersController controller;
  final PanelConnection connection;

  /// Called with the tapped server.
  final ValueChanged<ServerItem> onOpen;

  /// The server open in the second pane (wide layout).
  final ServerTarget? selected;

  @override
  State<ServersPane> createState() => _ServersPaneState();
}

class _ServersPaneState extends State<ServersPane> {
  static const double _pullDistance = 72;

  late final TextEditingController _search = TextEditingController(
    text: widget.controller.query,
  );
  final FocusNode _searchFocus = FocusNode();
  Timer? _clock;
  bool _armed = false;

  ServersController get _ctl => widget.controller;

  @override
  void initState() {
    super.initState();
    _search.addListener(_searchChanged);
    // Keeps "Updated x ago" current.
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  void _searchChanged() => _ctl.search(_search.text);

  @override
  void dispose() {
    _clock?.cancel();
    _search.removeListener(_searchChanged);
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is ScrollUpdateNotification) {
      if (n.dragDetails != null) {
        _armed = n.metrics.pixels <= -_pullDistance;
      } else if (_armed) {
        _armed = false;
        unawaited(_ctl.refresh());
      }
    } else if (n is ScrollEndNotification && _armed) {
      _armed = false;
      unawaited(_ctl.refresh());
    }
    return false;
  }

  Future<void> _pickFilter(_FilterKind kind) async {
    _searchFocus.unfocus();
    final t = I18nScope.of(context);
    final filters = _ctl.filters;
    final (title, allLabel, choices, current) = switch (kind) {
      _FilterKind.state => (
        t.text('mobile.servers.filter.state'),
        t.text('mobile.servers.filter.all_states'),
        stateChoices(_ctl.items),
        filters.state,
      ),
      _FilterKind.cluster => (
        t.text('mobile.servers.filter.cluster'),
        t.text('mobile.servers.filter.all_clusters'),
        clusterChoices(_ctl.items),
        filters.cluster,
      ),
      _FilterKind.game => (
        t.text('mobile.servers.filter.game'),
        t.text('mobile.servers.filter.all_games'),
        gameChoices(_ctl.items),
        filters.game,
      ),
    };
    final picked = await showFilterSheet(
      context,
      title: title,
      allLabel: allLabel,
      choices: choices,
      current: current,
      labelOf: kind == _FilterKind.state
          ? (v) => t.text(ServerState.parse(v).messageId)
          : (v) => v,
      countFor: (v) => _ctl.countWith(_with(filters, kind, v)),
    );
    if (picked == null || !mounted) return;
    _ctl.setFilters(_with(filters, kind, picked.$1));
  }

  static ServerFilters _with(
    ServerFilters filters,
    _FilterKind kind,
    String? value,
  ) => switch (kind) {
    _FilterKind.state => filters.copyWith(state: value),
    _FilterKind.cluster => filters.copyWith(cluster: value),
    _FilterKind.game => filters.copyWith(game: value),
  };

  @override
  Widget build(BuildContext context) {
    final host = Uri.tryParse(widget.connection.address)?.host ?? '';
    return GpScreen(
      topBar: GpTopBar.large(
        title: context.t('mobile.servers.title'),
        subtitle: context.t('mobile.servers.subtitle', {
          'address': host,
          'account': widget.connection.accountName,
        }),
      ),
      body: ListenableBuilder(
        listenable: _ctl,
        builder: (context, _) => NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: _list(context),
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, _FilterKind kind) {
    final t = I18nScope.of(context);
    final f = _ctl.filters;
    final (value, name) = switch (kind) {
      _FilterKind.state => (
        f.state == null ? null : t.text(ServerState.parse(f.state).messageId),
        t.text('mobile.servers.filter.state'),
      ),
      _FilterKind.cluster => (
        f.cluster,
        t.text('mobile.servers.filter.cluster'),
      ),
      _FilterKind.game => (f.game, t.text('mobile.servers.filter.game')),
    };
    return GpFilterChip(
      label: value ?? name,
      active: value != null,
      clearLabel: t.text('mobile.servers.filter.clear', args: {'name': name}),
      onPressed: () => unawaited(_pickFilter(kind)),
      onClear: () => _ctl.setFilters(_with(f, kind, null)),
    );
  }

  Widget _list(BuildContext context) {
    final t = I18nScope.of(context);
    final ctl = _ctl;
    final visible = ctl.visible;
    final error = ctl.error;
    final skeleton = ctl.loading && ctl.items.isEmpty;
    final empty =
        !ctl.loading && ctl.items.isEmpty && !ctl.offline && error == null;
    final children = <Widget>[
      GpSearchField(
        controller: _search,
        focusNode: _searchFocus,
        placeholder: context.t('mobile.servers.search_placeholder'),
      ),
      if (!empty && !skeleton)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _chip(context, _FilterKind.state),
              const SizedBox(width: 8),
              _chip(context, _FilterKind.cluster),
              const SizedBox(width: 8),
              _chip(context, _FilterKind.game),
            ],
          ),
        ),
      for (final cluster in ctl.unreachableClusters)
        GpBanner(
          kind: GpBannerKind.warning,
          title: context.t('mobile.servers.cluster_unreachable.title', {
            'cluster': cluster,
          }),
          body: context.t('mobile.servers.cluster_unreachable.body', {
            'cluster': cluster,
          }),
        ),
      if (ctl.partial)
        GpBanner(
          kind: GpBannerKind.warning,
          title: context.t('mobile.servers.partial.title'),
          body: context.t('mobile.servers.partial.body'),
        ),
      if (ctl.offline)
        GpBanner(
          kind: GpBannerKind.info,
          icon: GpIcons.offline,
          title: context.t('mobile.servers.offline.title'),
          body: context.t('mobile.servers.offline.body'),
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
      if (skeleton)
        for (var i = 0; i < 4; i++) const _SkeletonRow()
      else if (empty)
        _EmptyState(onRefresh: () => unawaited(ctl.refresh()))
      else ...[
        _CountLine(
          shown: visible.length,
          total: ctl.items.length,
          refreshing: ctl.refreshing,
          offline: ctl.offline,
          updated: ctl.fetchedAt == null ? null : updatedAgo(t, ctl.fetchedAt!),
          onRefresh: () => unawaited(ctl.refresh()),
        ),
        for (final item in visible)
          GpServerRow(
            name: item.name,
            game: item.game,
            initials: item.initials,
            players: item.state == ServerState.unknown
                ? '–'
                : playersText(item.playersOnline, item.playersMax),
            cluster: item.cluster,
            state: item.state,
            cpu: item.cpuFraction,
            memory: item.memoryFraction,
            selected: item.target == widget.selected,
            onPressed: () {
              _searchFocus.unfocus();
              widget.onOpen(item);
            },
          ),
        if (visible.isEmpty && ctl.items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 48, 16, 0),
            child: GpEmptyState(
              icon: GpIcons.search,
              title: context.t('mobile.servers.no_match.title'),
              body: ctl.query.trim().isEmpty
                  ? context.t('mobile.servers.no_match.body_filters')
                  : context.t('mobile.servers.no_match.body_query', {
                      'query': ctl.query.trim(),
                    }),
              actionLabel: ctl.filters.isActive
                  ? context.t('mobile.servers.filter.clear_all')
                  : null,
              onAction: () => ctl.setFilters(const ServerFilters()),
            ),
          ),
      ],
    ];
    final bottom = MediaQuery.paddingOf(context).bottom;
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(24, 8, 24, 24 + bottom),
          sliver: SliverList.separated(
            itemCount: children.length,
            itemBuilder: (context, i) => children[i],
            separatorBuilder: (context, i) => const SizedBox(height: 12),
          ),
        ),
      ],
    );
  }
}

enum _FilterKind { state, cluster, game }

/// "6 servers" / "3 of 6 servers" and "Updated just now", one button that
/// refreshes.
class _CountLine extends StatelessWidget {
  const _CountLine({
    required this.shown,
    required this.total,
    required this.refreshing,
    required this.offline,
    required this.updated,
    required this.onRefresh,
  });

  final int shown;
  final int total;
  final bool refreshing;
  final bool offline;
  final String? updated;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final count = shown == total
        ? context.t('mobile.servers.count', {'n': total})
        : context.t('mobile.servers.count_of', {'n': shown, 'total': total});
    final status = refreshing
        ? context.t('mobile.servers.refreshing')
        : updated ?? context.t('mobile.servers.pull_hint');
    return GpPressable(
      label: context.t('mobile.servers.refresh_label', {
        'status': '$count. $status',
      }),
      onPressed: onRefresh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          children: [
            Text(count, style: GpText.caption.copyWith(color: c.muted)),
            const Spacer(),
            if (refreshing)
              GpSpin(child: GpIcon(GpIcons.refresh, color: c.accent, size: 14))
            else if (offline)
              GpIcon(GpIcons.offline, color: c.muted, size: 14),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                status,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GpText.caption.copyWith(color: c.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: context.t('mobile.servers.loading'),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(GpSpace.cardRadius),
          border: Border.all(color: c.border),
        ),
        child: const Row(
          children: [
            GpSkeleton(height: 44, width: 44, radius: 12),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GpSkeleton(height: 16, width: 140),
                  SizedBox(height: 8),
                  GpSkeleton(height: 12, width: 90),
                  SizedBox(height: 10),
                  GpSkeleton(height: 12, width: 120),
                ],
              ),
            ),
            SizedBox(width: 12),
            GpSkeleton(height: 28, width: 80, radius: 14),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 72, 16, 0),
    child: GpEmptyState(
      icon: GpIcons.server,
      title: context.t('mobile.servers.empty.title'),
      body: context.t('mobile.servers.empty.body'),
      actionLabel: context.t('mobile.servers.refresh'),
      onAction: onRefresh,
    ),
  );
}
