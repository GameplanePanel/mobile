import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/storage/panel_connection.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/theme/theme.dart';
import '../panels/panels_pane.dart';
import '../panels/panels_scope.dart';
import '../server/server_screen.dart';
import '../servers/server_item.dart';
import '../servers/servers_controller.dart';
import '../servers/servers_pane.dart';
import '../settings/settings_pane.dart';
import '../widgets/widget_link.dart';

/// Width from which the shell shows a navigation rail and two panes.
const double wideLayoutWidth = 840;

/// The signed-in app: Servers, Panels and Settings behind a bottom bar, or
/// from [wideLayoutWidth] dp a navigation rail with the servers list on the
/// left and the open server on the right.
class HomeShell extends StatefulWidget {
  const HomeShell({required this.connection, super.key});

  final PanelConnection connection;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final ServersController _servers;
  int _tab = 0;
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
    setState(() => _tab = 0);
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
    if (MediaQuery.sizeOf(context).width >= wideLayoutWidth) {
      setState(() => _open = item);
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

  List<GpNavItem> _items(BuildContext context) => [
    GpNavItem(icon: GpIcons.server, label: context.t('mobile.nav.servers')),
    GpNavItem(icon: GpIcons.layers, label: context.t('mobile.nav.panels')),
    GpNavItem(icon: GpIcons.settings, label: context.t('mobile.nav.settings')),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= wideLayoutWidth;
    return wide ? _wide(context) : _phone(context);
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
            index: _tab,
            children: [
              _serversPane(wide: false),
              const PanelsPane(),
              const SettingsPane(),
            ],
          ),
        ),
        GpBottomNav(
          items: _items(context),
          selected: _tab,
          onSelected: (i) => setState(() => _tab = i),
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
            selected: _tab,
            onSelected: (i) => setState(() => _tab = i),
          ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: [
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
                              active: _tab == 0,
                            ),
                    ),
                  ],
                ),
                const _Centered(child: PanelsPane()),
                const SettingsPane(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Keeps a single-column pane to a readable width on a wide screen.
class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.topStart,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: child,
    ),
  );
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
