import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../core/storage/panel_connection.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/theme/theme.dart';
import '../panels/panels_scope.dart';
import '../servers/server_item.dart';
import '../session/session.dart';
import 'backups_controller.dart';
import 'backups_tab.dart';
import 'console_controller.dart';
import 'console_tab.dart';
import 'events_controller.dart';
import 'events_tab.dart';
import 'files/files_controller.dart';
import 'files/files_tab.dart';
import 'logs_controller.dart';
import 'logs_tab.dart';
import 'mods/modpacks_tab.dart';
import 'mods/mods_controller.dart';
import 'mods/mods_tab.dart';
import 'overview_tab.dart';
import 'players_controller.dart';
import 'live_stream.dart';
import 'players_tab.dart';
import 'server_controller.dart';
import 'server_menu.dart';
import 'server_tabs.dart';
import 'settings/settings_tab.dart';
import 'settings/share_links_page.dart';

/// "Server" (`Screen / Server` in `mobile.fig`): header, tabs Overview,
/// Console, Logs, Players, Files, Mods, Modpacks, Backups, Events and
/// Settings (each but Overview shown only when the panel allows it), and
/// start, wake, restart and stop on the Overview. On a
/// wide screen it is the second pane ([embedded]): no back button, and
/// the power buttons sit in the header.
class ServerScreen extends StatefulWidget {
  const ServerScreen({
    required this.connection,
    required this.item,
    this.offline = false,
    this.fetchedAt,
    this.embedded = false,
    this.active = true,
    super.key,
  });

  final PanelConnection connection;
  final ServerItem item;

  /// The list was the last known one when this screen was opened.
  final bool offline;
  final DateTime? fetchedAt;
  final bool embedded;

  /// The screen is on show. On a wide screen the second pane stays built
  /// when another tab of the shell is selected; it then pauses its polling
  /// and streams.
  final bool active;

  @override
  State<ServerScreen> createState() => _ServerScreenState();
}

class _ServerScreenState extends State<ServerScreen> {
  late final ServerController _controller;
  late final EventsController _events;
  late final ConsoleController _console;
  late final LogsController _logs;
  late final PlayersController _players;
  late final BackupsController _backups;
  late final FilesController _files;
  late final ModsController _mods;
  late final ModpackController _modpack;
  late final AppLifecycleListener _lifecycle;
  final GpToastController _toast = GpToastController();
  ServerTab _tab = ServerTab.overview;
  bool _foreground = true;
  bool _eventsRequested = false;
  bool _streamClosed = false;
  Timer? _eventsTimer;

  @override
  void initState() {
    super.initState();
    final panels = PanelsScope.read(context);
    final client = panels.clientFor(widget.connection);
    _controller = ServerController(
      panels: panels,
      client: client,
      panelId: widget.connection.panelId,
      item: widget.item,
      offline: widget.offline,
      fetchedAt: widget.fetchedAt,
    )..onOutcome = _outcome;
    _events = EventsController(client: client, server: _controller);
    _console = ConsoleController(client: client, server: _controller);
    _logs = LogsController(client: client, server: _controller);
    _players = PlayersController(client: client, server: _controller);
    _backups = BackupsController(client: client, server: _controller);
    _files = FilesController(client: client, server: _controller);
    _mods = ModsController(client: client, server: _controller);
    _modpack = ModpackController(
      client: client,
      server: _controller,
      mods: _mods,
    );
    _controller.addListener(_accessChanged);
    _console.addListener(_streamsChanged);
    _logs.addListener(_streamsChanged);
    _lifecycle = AppLifecycleListener(
      onResume: () => _setForeground(true),
      onHide: () => _setForeground(false),
    );
    if (widget.active) _controller.resume();
    _eventsTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_shown && _tab == ServerTab.overview) {
        unawaited(_events.refresh());
      }
    });
    _applyActive();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _eventsTimer?.cancel();
    _controller.removeListener(_accessChanged);
    _console.removeListener(_streamsChanged);
    _logs.removeListener(_streamsChanged);
    // The tab controllers stop their streams and timers before the shared
    // client closes with the server controller.
    _console.dispose();
    _logs.dispose();
    _players.dispose();
    _backups.dispose();
    _files.dispose();
    _modpack.dispose();
    _mods.dispose();
    _events.dispose();
    _controller.dispose();
    _toast.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ServerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _applyShown();
  }

  /// In front of the user: the app is in the foreground and the screen is
  /// not hidden behind another tab of the shell.
  bool get _shown => _foreground && widget.active;

  void _setForeground(bool foreground) {
    _foreground = foreground;
    _applyShown();
  }

  void _applyShown() {
    if (_shown) {
      _controller.resume();
    } else {
      _controller.pause();
    }
    _applyActive();
  }

  /// A live tab the panel closed because the access changed stays on
  /// screen with its notice until the user leaves it.
  bool _closed(ServerTab tab) => switch (tab) {
    ServerTab.console => _console.status == LiveStatus.accessChanged,
    ServerTab.logs => _logs.status == LiveStatus.accessChanged,
    _ => false,
  };

  void _streamsChanged() {
    if (!mounted) return;
    final closed = _closed(_tab);
    if (closed != _streamClosed) setState(() => _streamClosed = closed);
  }

  /// A tab whose access was withdrawn gives way to Overview, unless it
  /// shows the access-changed notice.
  void _accessChanged() {
    if (!mounted) return;
    if (_controller.accessLoaded &&
        !_tab.visible(_controller) &&
        _tab != ServerTab.overview) {
      // The live view reports the revocation a moment after the access is
      // read; look again once it has.
      unawaited(
        Future<void>.delayed(Duration.zero, () {
          if (mounted && !_tab.visible(_controller) && !_closed(_tab)) {
            _select(ServerTab.overview);
          }
        }),
      );
    }
    if (!_eventsRequested && _controller.can(ServerActions.eventsView)) {
      _eventsRequested = true;
      unawaited(_events.refresh());
    }
  }

  void _select(ServerTab tab) {
    if (tab == _tab) return;
    setState(() => _tab = tab);
    _applyActive();
  }

  void _applyActive() {
    _console.setActive(_shown && _tab == ServerTab.console);
    _logs.setActive(_shown && _tab == ServerTab.logs);
    _players.setActive(_shown && _tab == ServerTab.players);
    _backups.setActive(_shown && _tab == ServerTab.backups);
    _files.setActive(_shown && _tab == ServerTab.files);
    _mods.setActive(_shown && _tab == ServerTab.mods);
    _modpack.setActive(_shown && _tab == ServerTab.modpacks);
  }

  void _outcome(PowerAction action, Object? error) {
    if (!mounted) return;
    final name = widget.item.name;
    final key = action.name;
    if (error == null) {
      _toast.show(
        GpToastData(
          message: context.t('mobile.server.toast_$key', {'name': name}),
        ),
      );
      unawaited(_events.refresh());
      return;
    }
    final forbidden = error is ApiError && error.isForbidden;
    _toast.show(
      GpToastData(
        message: forbidden
            ? context.t('mobile.server.toast_not_allowed')
            : context.t('mobile.server.toast_${key}_failed', {'name': name}),
        error: true,
        actionLabel: forbidden ? null : context.t('mobile.common.retry'),
        onAction: forbidden ? null : () => unawaited(_controller.run(action)),
      ),
    );
  }

  Future<void> _confirmAndRun(PowerAction action) async {
    final name = widget.item.name;
    final players = _controller.server?.agent?.playersOnline;
    if (action == PowerAction.stop || action == PowerAction.restart) {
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

  /// The entries of the ⋮ button; none until the access is known, and none
  /// on a server that is gone or shown from the last known list.
  List<ServerMenuItem> _menuItems(BuildContext context) {
    final ctl = _controller;
    if (!ctl.accessLoaded || ctl.gone || ctl.access == null) return const [];
    final session = SessionScope.of(context);
    return serverMenuItems(
      session: session,
      target: ctl.target,
      can: ctl.can,
      canShare: ServerRights(session, ctl).shareLinks,
    );
  }

  Future<void> _openMenu(List<ServerMenuItem> items) async {
    final chosen = await showServerMenu(context, items);
    if (chosen == null || !mounted) return;
    switch (chosen) {
      case ServerMenuItem.run:
        await runServerAction(context, _controller.target);
      case ServerMenuItem.clone:
        await cloneServer(context, _controller.target);
      case ServerMenuItem.share:
        await pushScreen<void>(
          context,
          ShareLinksPage(target: _controller.target),
        );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final ctl = _controller;
      final shownTabs = visibleTabs(ctl);
      final keep = !shownTabs.contains(_tab) && _closed(_tab);
      final tabs = keep
          ? [
              for (final t in ServerTab.values)
                if (t == _tab || shownTabs.contains(t)) t,
            ]
          : shownTabs;
      final tab = tabs.contains(_tab) ? _tab : ServerTab.overview;
      final wide = widget.embedded;
      final c = context.colors;
      final menu = _menuItems(context);
      final more = menu.isEmpty || ctl.offline
          ? null
          : GpBarAction(
              icon: GpIcons.more,
              label: context.t('mobile.server.menu.title'),
              onPressed: () => unawaited(_openMenu(menu)),
            );
      final top = wide
          ? SizedBox(height: MediaQuery.paddingOf(context).top + 8)
          : GpTopBar.compact(
              leading: GpBarAction(
                icon: GpIcons.back,
                label: context.t('mobile.common.back'),
                onPressed: () =>
                    unawaited(Navigator.of(context).maybePop<void>()),
              ),
              trailing: more,
            );
      if (ctl.gone) {
        return GpScreen(
          topBar: top,
          body: ListView(
            padding: const EdgeInsets.fromLTRB(24, 150, 24, 24),
            children: [
              GpEmptyState(
                icon: GpIcons.eye,
                title: context.t('mobile.server.gone.title'),
                body: context.t('mobile.error.server_not_found'),
              ),
              if (!wide) ...[
                const SizedBox(height: 16),
                GpButton(
                  label: context.t('mobile.server.back_to_servers'),
                  kind: GpButtonKind.secondary,
                  onPressed: () =>
                      unawaited(Navigator.of(context).maybePop<void>()),
                ),
              ],
            ],
          ),
        );
      }
      final buttons = _powerButtons(context);
      return GpScreen(
        topBar: top,
        bottomBar: !wide && tab == ServerTab.overview
            ? _bottom(context, buttons)
            : null,
        body: ColoredBox(
          color: c.background,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                item: widget.item,
                controller: ctl,
                actions: wide && buttons.isNotEmpty ? buttons : null,
                more: wide ? more : null,
              ),
              const SizedBox(height: 12),
              if (tabs.length > 1)
                GpTabs(
                  labels: [for (final t in tabs) context.t(t.messageId)],
                  selected: tabs.indexOf(tab),
                  onSelected: (i) => _select(tabs[i]),
                )
              else
                Container(height: 1, color: c.separator),
              Expanded(
                child: GpToastLayer(controller: _toast, child: _tabBody(tab)),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _tabBody(ServerTab tab) => switch (tab) {
    ServerTab.overview => OverviewTab(
      controller: _controller,
      events: _events,
      item: widget.item,
    ),
    ServerTab.console => ConsoleTab(controller: _console),
    ServerTab.logs => LogsTab(controller: _logs),
    ServerTab.players => PlayersTab(
      controller: _players,
      toast: _toast,
      serverName: widget.item.name,
    ),
    ServerTab.files => FilesTab(controller: _files),
    ServerTab.mods => ModsTab(controller: _mods),
    ServerTab.modpacks => ModpacksTab(
      controller: _modpack,
      onOpenFiles: (path) {
        unawaited(_files.open(path.startsWith('/') ? path : '/$path'));
        _select(ServerTab.files);
      },
    ),
    ServerTab.events => EventsTab(controller: _events),
    ServerTab.settings => SettingsTab(controller: _controller),
    ServerTab.backups => BackupsTab(
      controller: _backups,
      serverName: widget.item.name,
      toast: _toast,
    ),
  };

  /// The power buttons the state and the access allow, in the order of the
  /// design: Start or Wake first, then Restart, then Stop.
  List<Widget> _powerButtons(BuildContext context) {
    final ctl = _controller;
    if (!ctl.accessLoaded) return const [];
    final server = ctl.server;
    final state = server == null ? widget.item.state : serverStateOf(server);
    final (start, wake, restart, stop) = switch (state) {
      ServerState.running || ServerState.starting => (false, false, true, true),
      ServerState.stopped => (true, false, false, false),
      ServerState.failed => (true, false, true, true),
      ServerState.sleeping => (false, true, false, true),
      ServerState.stopping => (false, false, false, false),
      ServerState.unknown => (true, false, true, true),
    };
    return [
      if (start && ctl.can(ServerActions.powerStart))
        _powerButton(context, PowerAction.start, GpButtonKind.primary),
      if (wake && ctl.can(ServerActions.powerWake))
        _powerButton(context, PowerAction.wake, GpButtonKind.primary),
      if (restart && ctl.can(ServerActions.powerRestart))
        _powerButton(context, PowerAction.restart, GpButtonKind.secondary),
      if (stop && ctl.can(ServerActions.powerStop))
        _powerButton(context, PowerAction.stop, GpButtonKind.danger),
    ];
  }

  Widget? _bottom(BuildContext context, List<Widget> buttons) {
    final ctl = _controller;
    if (!ctl.accessLoaded) return null;
    final anyPower = [
      ServerActions.powerStart,
      ServerActions.powerWake,
      ServerActions.powerRestart,
      ServerActions.powerStop,
    ].any(ctl.can);
    if (!anyPower) {
      return GpNoticeBar(text: context.t('mobile.server.read_only'));
    }
    if (buttons.isEmpty) return null;
    return GpActionBar(separator: true, children: buttons);
  }

  Widget _powerButton(
    BuildContext context,
    PowerAction action,
    GpButtonKind kind,
  ) {
    final ctl = _controller;
    final server = ctl.server;
    final state = server == null ? widget.item.state : serverStateOf(server);
    // Restart waits until the server has reached the state it is heading
    // for.
    final disabled =
        ctl.offline ||
        ctl.refreshFailed ||
        (ctl.running != null && ctl.running != action) ||
        (action == PowerAction.restart && state == ServerState.starting);
    return GpButton(
      label: context.t('mobile.server.${action.name}'),
      kind: kind,
      busy: ctl.running == action,
      onPressed: disabled ? null : () => unawaited(_confirmAndRun(action)),
    );
  }
}

/// Game tile, name, state chip, game and cluster; on a wide screen the
/// power buttons on the right.
class _Header extends StatelessWidget {
  const _Header({
    required this.item,
    required this.controller,
    required this.actions,
    this.more,
  });

  final ServerItem item;
  final ServerController controller;
  final List<Widget>? actions;

  /// The ⋮ button, in the header on a wide screen.
  final GpBarAction? more;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final server = controller.server;
    final state = server == null ? item.state : serverStateOf(server);
    final game = server == null ? item.game : gameLabel(server.templateName);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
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
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
          if (actions != null)
            for (final a in actions!) ...[
              const SizedBox(width: 12),
              SizedBox(width: 126, child: a),
            ],
          if (more != null) ...[
            const SizedBox(width: 8),
            GpIconButton(
              icon: more!.icon,
              label: more!.label,
              onPressed: more!.onPressed,
            ),
          ],
        ],
      ),
    );
  }
}
