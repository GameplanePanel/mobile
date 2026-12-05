import '../../core/i18n/translator.dart';
import '../../core/storage/panel_connection.dart';
import '../../ui/components/state_chip.dart';
import '../servers/server_item.dart';

/// Why a panel's snapshot shows what it shows (`status` of the contract in
/// `specs.md`, Widgets).
enum WidgetStatus {
  /// The list is the answer of the panel at [WidgetSnapshot.fetchedAt].
  ok('ok'),

  /// The phone holds no session for the panel (never signed in, signed out,
  /// or the 12 hour session ended): no server data is kept.
  signIn('sign_in'),

  /// The panel refused the list (`403`): no server data is kept.
  noAccess('no_access'),

  /// The panel did not answer: the last known list stays, marked with its
  /// age.
  unreachable('unreachable');

  const WidgetStatus(this.wire);

  /// The value written to the snapshot.
  final String wire;
}

/// A namespace (or a whole cluster, when [namespace] is empty) whose servers
/// the panel withheld from the list (`forbidden` issue): a server of a
/// widget that is missing and sits there has lost its access instead of
/// being gone.
class WidgetAccessGap {
  const WidgetAccessGap({required this.cluster, required this.namespace});

  final String cluster;
  final String namespace;

  Map<String, Object?> toJson() => <String, Object?>{
    'cluster': cluster,
    'namespace': namespace,
  };
}

/// One server of a snapshot with every text the native views show for it,
/// already in the language of the app.
class WidgetServer {
  const WidgetServer({
    required this.cluster,
    required this.namespace,
    required this.name,
    required this.game,
    required this.initials,
    required this.state,
    required this.stateLabel,
    required this.playersLabel,
    required this.playersShort,
    required this.description,
  });

  /// Builds the entry of [server]; texts come from [t].
  factory WidgetServer.from(CachedServer server, Translator t) {
    final state = ServerState.parse(server.state);
    final game = gameLabel(server.game ?? '');
    final online = server.players;
    final short = playersText(online, server.playersMax);
    final stateLabel = t.text(state.messageId);
    return WidgetServer(
      cluster: server.cluster,
      namespace: server.namespace,
      name: server.name,
      game: game,
      initials: initialsOf(game, server.name),
      state: state,
      stateLabel: stateLabel,
      playersLabel: online == null
          ? short
          : server.playersMax == null
          ? t.text('mobile.widget.players_count', args: {'n': online})
          : t.text(
              'mobile.widget.players_of',
              args: {'online': online, 'max': server.playersMax},
            ),
      playersShort: short,
      description: t.text(
        'mobile.servers.row_label',
        args: {
          'name': server.name,
          'game': game,
          'state': stateLabel,
          'players': short,
          'cluster': server.cluster,
        },
      ),
    );
  }

  final String cluster;
  final String namespace;
  final String name;
  final String game;
  final String initials;
  final ServerState state;
  final String stateLabel;

  /// "14/20 players", "14 players" or a dash.
  final String playersLabel;

  /// "14/20", "14" or a dash.
  final String playersShort;

  /// Screen reader text of the server.
  final String description;

  Map<String, Object?> toJson() => <String, Object?>{
    'cluster': cluster,
    'namespace': namespace,
    'name': name,
    'game': game,
    'initials': initials,
    'state': state.name,
    'stateLabel': stateLabel,
    'playersLabel': playersLabel,
    'playersShort': playersShort,
    'description': description,
  };
}

/// The data of one panel for every widget that shows it (one entry per
/// panel in the widget storage, see `WidgetKeys`). A widget picks its server
/// (or the first ones) out of [servers]; the native views only lay it out.
class WidgetSnapshot {
  const WidgetSnapshot({
    required this.panelId,
    required this.host,
    required this.status,
    this.fetchedAt,
    this.servers = const <WidgetServer>[],
    this.noAccess = const <WidgetAccessGap>[],
  });

  /// The snapshot of [connection] for [status] from [servers] read at
  /// [fetchedAt]. A signed-out or refused panel keeps no server data (a
  /// refused one keeps the time of the answer, so a later write from older
  /// data does not replace it).
  factory WidgetSnapshot.of(
    PanelConnection connection, {
    required WidgetStatus status,
    required Translator translator,
    List<CachedServer> servers = const <CachedServer>[],
    DateTime? fetchedAt,
    List<WidgetAccessGap> noAccess = const <WidgetAccessGap>[],
  }) {
    final keep =
        status == WidgetStatus.ok || status == WidgetStatus.unreachable;
    return WidgetSnapshot(
      panelId: connection.panelId,
      host: connection.instanceName,
      status: status,
      fetchedAt: keep || status == WidgetStatus.noAccess ? fetchedAt : null,
      servers: keep
          ? [for (final s in servers) WidgetServer.from(s, translator)]
          : const <WidgetServer>[],
      noAccess: keep ? noAccess : const <WidgetAccessGap>[],
    );
  }

  final String panelId;

  /// The panel's host name, shown in the list widget header.
  final String host;
  final WidgetStatus status;

  /// When [servers] were read from the panel; null when never.
  final DateTime? fetchedAt;
  final List<WidgetServer> servers;
  final List<WidgetAccessGap> noAccess;

  Map<String, Object?> toJson() => <String, Object?>{
    'version': 1,
    'panelId': panelId,
    'host': host,
    'status': status.wire,
    'fetchedAt': fetchedAt?.millisecondsSinceEpoch,
    'servers': <Object?>[for (final s in servers) s.toJson()],
    'noAccess': <Object?>[for (final g in noAccess) g.toJson()],
  };
}

/// The panels a widget can be set up for: written next to the snapshots so
/// the iOS "Edit Widget" sheet can offer them.
class WidgetPanelRef {
  const WidgetPanelRef({required this.id, required this.host});

  final String id;
  final String host;

  Map<String, Object?> toJson() => <String, Object?>{'id': id, 'host': host};
}

/// The texts the native views show that do not belong to one server,
/// resolved in the language of the app (message ids `mobile.widget.*`). The
/// keys are read by the Kotlin and Swift parts. A `{time}`, `{shown}` or
/// `{total}` in a value is replaced on the phone: the clock time follows the
/// phone's 12 or 24 hour setting.
Map<String, String> widgetStrings(Translator t) {
  String time(String id) => t.text(id, args: const {'time': '{time}'});
  return <String, String>{
    'updated': time('mobile.widget.updated'),
    'dataFrom': time('mobile.widget.data_from'),
    'fromTime': time('mobile.widget.from_time'),
    'cannotReach': t.text('mobile.widget.cannot_reach'),
    'signInTitle': t.text('mobile.widget.sign_in.title'),
    'signInBody': t.text('mobile.widget.sign_in.body'),
    'noAccessTitle': t.text('mobile.widget.no_access.title'),
    'noAccessBody': t.text('mobile.widget.no_access.body'),
    'goneTitle': t.text('mobile.widget.gone.title'),
    'goneBody': t.text('mobile.widget.gone.body'),
    'noDataTitle': t.text('mobile.widget.no_data.title'),
    'noDataBody': t.text('mobile.widget.no_data.body'),
    'listTitle': t.text('mobile.widget.list_title'),
    'empty': t.text('mobile.widget.empty'),
    'more': t.text(
      'mobile.widget.more',
      args: const {'shown': '{shown}', 'total': '{total}'},
    ),
  };
}
