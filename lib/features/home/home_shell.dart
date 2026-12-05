import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/storage/panel_connection.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/theme/theme.dart';
import '../backups/backups_pane.dart';
import '../more/more_pane.dart';
import '../panels/panels_scope.dart';
import '../server/server_screen.dart';
import '../servers/server_item.dart';
import '../servers/servers_controller.dart';
import '../servers/servers_pane.dart';
import '../widgets/widget_link.dart';
import 'home_pane.dart';

/// Width from which the shell shows a navigation rail and two panes.
const double wideLayoutWidth = 840;

/// The four root screens of the signed-in app.
enum RootTab { home, servers, backups, more }

/// What the root screens can ask of the shell: open a server, switch to
/// another root, and the shared list of servers.
class ShellScope extends InheritedWidget {
  const ShellScope({
    required this.servers,
    required this.connection,
    required this.openServer,
    required this.selectTab,
    required super.child,
    super.key,
  });

  final ServersController servers;
  final PanelConnection connection;
  final ValueChanged<ServerItem> openServer;
  final ValueChanged<RootTab> selectTab;

  static ShellScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ShellScope>();

  @override
  bool updateShouldNotify(ShellScope oldWidget) =>
      oldWidget.servers != servers || oldWidget.connection != connection;
}

/// The signed-in app: Home, Servers, Backups and More behind a bottom bar,
/// or from [wideLayoutWidth] dp a navigation rail. The bar shows on these
/// four roots only; every other screen is pushed and has a back button.
class HomeShell extends StatefulWidget {
  const HomeShell({required this.connection, super.key});

  final PanelConnection connection;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final ServersController _servers;
  RootTab _tab = RootTab.home;
  ServerItem? _open;
  WidgetLinkController? _links;

  /// A tap on a widget asked for this server before the list had it.
  WidgetLink? _waitingLink;

  @override
  void initState() {
    super.initState();
    final panels = PanelsScope.read(context);
    _servers = ServersController(
      panels: panels,
      client: panels.clientFor(widget.connection),
      connection: widget.connection,
    )..addListener(_serversChanged);
    unawaited(_servers.refresh());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final links = WidgetLinkScope.of(context);
    if (!identical(links, _links)) {
      _links?.removeListener(_takeLink);
      _links = links..addListener(_takeLink);
      // The shell may have been built after the tap: look once it is up.
      WidgetsBinding.instance.addPostFrameCallback((_) => _takeLink());
    }
  }

  @override
  void dispose() {
    _links?.removeListener(_takeLink);
    _servers
      ..removeListener(_serversChanged)
      ..dispose();
    super.dispose();
  }

  /// A tap on a widget (FR-032): the server it shows, or the list.
  void _takeLink() {
    if (!mounted) return;
    final link = _links?.take(widget.connection.panelId);
    if (link == null) return;
    setState(() => _tab = RootTab.servers);
    if (link.name == null) return;
    _waitingLink = link;
    _showWaitingLink();
  }

  void _serversChanged() {
    if (_waitingLink != null && !_servers.loading) _showWaitingLink();
  }

  /// Opens the server of [_waitingLink] when the list has it. While the first
  /// answer is awaited the last known list is used; a server that is in
  /// neither leaves the list on show.
  void _showWaitingLink() {
    final link = _waitingLink;
    if (link == null || !mounted) return;
    final item = _servers.items
        .where(
          (s) =>
              s.name == link.name &&
              s.cluster == (link.cluster ?? '') &&
              s.target.namespace == (link.namespace ?? ''),
        )
        .firstOrNull;
    if (item == null && _servers.loading) return;
    _waitingLink = null;
    if (item == null) return;
    _openServer(item);
  }

  /// Opens [item]: beside the list on a wide screen, pushed on a phone.
  void _openServer(ServerItem item) {
    if (MediaQuery.sizeOf(context).width >= wideLayoutWidth) {
      setState(() {
        _tab = RootTab.servers;
        _open = item;
      });
    } else {
      _openOnPhone(item);
    }
  }

  void _openOnPhone(ServerItem item) {
    unawaited(
      pushScreen<void>(
        context,
        ServerScreen(
          connection: widget.connection,
          item: item,
          offline: _servers.offline,
          fetchedAt: _servers.fetchedAt,
        ),
      ),
    );
  }

  void _select(RootTab tab) => setState(() => _tab = tab);

  List<GpNavItem> _items(BuildContext context) => [
    GpNavItem(icon: GpIcons.home, label: context.t('mobile.nav.home')),
    GpNavItem(icon: GpIcons.server, label: context.t('mobile.nav.servers')),
    GpNavItem(icon: GpIcons.archive, label: context.t('mobile.nav.backups')),
    GpNavItem(icon: GpIcons.menu, label: context.t('mobile.nav.more')),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= wideLayoutWidth;
    return ShellScope(
      servers: _servers,
      connection: widget.connection,
      openServer: _openServer,
      selectTab: _select,
      child: wide ? _wide(context) : _phone(context),
    );
  }

  Widget _serversPane({required bool wide}) => ServersPane(
    controller: _servers,
    connection: widget.connection,
    selected: wide ? _open?.target : null,
    onOpen: wide ? (item) => setState(() => _open = item) : _openOnPhone,
  );

  Widget _phone(BuildContext context) => ColoredBox(
    color: context.colors.background,
    child: Column(
      children: [
        Expanded(
          child: IndexedStack(
            index: _tab.index,
            children: [
              HomePane(active: _tab == RootTab.home),
              _serversPane(wide: false),
              BackupsPane(active: _tab == RootTab.backups),
              const MorePane(),
            ],
          ),
        ),
        GpBottomNav(
          items: _items(context),
          selected: _tab.index,
          onSelected: (i) => _select(RootTab.values[i]),
        ),
      ],
    ),
  );

  Widget _wide(BuildContext context) {
    final c = context.colors;
    final width = MediaQuery.sizeOf(context).width;
    final listWidth = (width * 0.34).clamp(340.0, 440.0);
    final open = _open;
    return ColoredBox(
      color: c.background,
      child: Row(
        children: [
          GpNavRail(
            items: _items(context),
            selected: _tab.index,
            onSelected: (i) => _select(RootTab.values[i]),
          ),
          Expanded(
            child: IndexedStack(
              index: _tab.index,
              children: [
                HomePane(active: _tab == RootTab.home, wide: true),
                Row(
                  children: [
                    SizedBox(width: listWidth, child: _serversPane(wide: true)),
                    Container(width: 1, color: c.separator),
                    Expanded(
                      child: open == null
                          ? const _NoServerOpen()
                          : ServerScreen(
                              key: ValueKey(open.target),
                              connection: widget.connection,
                              item: open,
                              offline: _servers.offline,
                              fetchedAt: _servers.fetchedAt,
                              embedded: true,
                              active: _tab == RootTab.servers,
                            ),
                    ),
                  ],
                ),
                BackupsPane(active: _tab == RootTab.backups, wide: true),
                const MorePane(wide: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NoServerOpen extends StatelessWidget {
  const _NoServerOpen();

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: GpEmptyState(
        icon: GpIcons.server,
        title: context.t('mobile.shell.no_server.title'),
        body: context.t('mobile.shell.no_server.body'),
      ),
    ),
  );
}
