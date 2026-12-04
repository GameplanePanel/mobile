import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/storage/panel_connection.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/messages.dart';
import '../../ui/navigation.dart';
import '../../ui/theme/theme.dart';
import '../panels/panels_scope.dart';
import '../panels/panels_screen.dart';
import '../server/server_screen.dart';
import 'server_item.dart';
import 'servers_controller.dart';

/// "Servers" (`Screen / Servers` in `mobile.fig`): every server the user may
/// see on the current panel, with search and pull to refresh.
class ServersScreen extends StatefulWidget {
  const ServersScreen({required this.connection, super.key});

  final PanelConnection connection;

  @override
  State<ServersScreen> createState() => _ServersScreenState();
}

class _ServersScreenState extends State<ServersScreen> {
  static const double _pullDistance = 72;

  late final ServersController _controller;
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  Timer? _clock;
  bool _armed = false;

  @override
  void initState() {
    super.initState();
    final panels = PanelsScope.read(context);
    _controller = ServersController(
      panels: panels,
      client: panels.clientFor(widget.connection),
      connection: widget.connection,
    );
    _search.addListener(() => _controller.search(_search.text));
    unawaited(_controller.refresh());
    // Keeps "Updated x ago" current.
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _controller.dispose();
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
        unawaited(_controller.refresh());
      }
    } else if (n is ScrollEndNotification && _armed) {
      _armed = false;
      unawaited(_controller.refresh());
    }
    return false;
  }

  void _open(ServerItem item) {
    _searchFocus.unfocus();
    unawaited(
      pushScreen<void>(
        context,
        ServerScreen(
          connection: widget.connection,
          item: item,
          offline: _controller.offline,
          fetchedAt: _controller.fetchedAt,
        ),
      ),
    );
  }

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
        trailing: GpBarAction(
          icon: GpIcons.layers,
          label: context.t('mobile.servers.panels_button'),
          onPressed: () =>
              unawaited(pushScreen<void>(context, const PanelsScreen())),
        ),
      ),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: _list(context),
        ),
      ),
    );
  }

  Widget _list(BuildContext context) {
    final c = context.colors;
    final t = I18nScope.of(context);
    final ctl = _controller;
    final visible = ctl.visible;
    final error = ctl.error;
    final empty =
        !ctl.loading && ctl.items.isEmpty && !ctl.offline && error == null;
    final children = <Widget>[
      GpSearchField(
        controller: _search,
        focusNode: _searchFocus,
        placeholder: context.t('mobile.servers.search_placeholder'),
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
      if (empty)
        _EmptyState(onRefresh: () => unawaited(ctl.refresh()))
      else ...[
        _RefreshHint(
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
            onPressed: () => _open(item),
          ),
        if (visible.isEmpty && ctl.items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              context.t('mobile.servers.no_match', {'query': ctl.query.trim()}),
              textAlign: TextAlign.center,
              style: GpText.bodySmall.copyWith(color: c.muted),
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

class _RefreshHint extends StatelessWidget {
  const _RefreshHint({
    required this.refreshing,
    required this.offline,
    required this.updated,
    required this.onRefresh,
  });

  final bool refreshing;
  final bool offline;
  final String? updated;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (refreshing) {
      return Semantics(
        label: context.t('mobile.servers.refreshing'),
        liveRegion: true,
        child: Center(
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.surface,
              shape: BoxShape.circle,
              border: Border.all(color: c.border),
            ),
            child: GpSpin(
              child: GpIcon(GpIcons.refresh, color: c.accent, size: 18),
            ),
          ),
        ),
      );
    }
    final String text;
    final TextStyle style;
    if (offline) {
      text = updated ?? '';
      style = GpText.chip.copyWith(color: c.muted);
    } else {
      text = updated == null
          ? context.t('mobile.servers.pull_hint')
          : context.t('mobile.servers.pull_hint_updated', {'updated': updated});
      style = GpText.small.copyWith(color: c.muted);
    }
    return GpPressable(
      label: context.t('mobile.servers.refresh_label', {'status': text}),
      onPressed: onRefresh,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GpIcon(
              offline ? GpIcons.offline : GpIcons.arrowDown,
              color: c.muted,
              size: 14,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(text, textAlign: TextAlign.center, style: style),
            ),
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
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 96, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.defaultSoft,
                borderRadius: BorderRadius.circular(20),
              ),
              child: GpIcon(
                GpIcons.server,
                color: c.defaultSoftForeground,
                size: 28,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            context.t('mobile.servers.empty.title'),
            textAlign: TextAlign.center,
            style: GpText.sheetTitle.copyWith(color: c.foreground),
          ),
          const SizedBox(height: 12),
          Text(
            context.t('mobile.servers.empty.body'),
            textAlign: TextAlign.center,
            style: GpText.bodySmall.copyWith(color: c.muted),
          ),
          const SizedBox(height: 12),
          GpButton(
            label: context.t('mobile.servers.refresh'),
            kind: GpButtonKind.secondary,
            onPressed: onRefresh,
          ),
        ],
      ),
    );
  }
}
