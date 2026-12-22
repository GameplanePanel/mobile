import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../core/storage/panel_connection.dart';
import '../../ui/components/state_chip.dart';
import '../panels/panels_controller.dart';
import 'server_item.dart';
import 'servers_filters.dart';

/// The server list of one panel (`GET /fleet/servers`), across clusters.
/// Starts from the last known list and keeps it when the panel cannot be
/// reached (offline: actions are disabled elsewhere).
class ServersController extends ChangeNotifier {
  ServersController({
    required this._panels,
    required this._client,
    required this.connection,
  }) : _items = [for (final s in connection.servers) ServerItem.fromCache(s)],
       _fetchedAt = connection.serversFetchedAt,
       _cache = connection.servers {
    _open.add(this);
  }

  static final Set<ServersController> _open = {};

  /// Reads every list on show again. For screens pushed above the shell,
  /// which cannot reach the list's controller through the widget tree.
  static void reloadOpen() {
    for (final controller in _open) {
      unawaited(controller.refresh());
    }
  }

  final PanelsController _panels;
  final PanelClient _client;
  final PanelConnection connection;

  List<ServerItem> _items;

  /// The last known list as stored, for servers of clusters that do not
  /// answer.
  List<CachedServer> _cache;
  DateTime? _fetchedAt;
  bool _loadedOnce = false;
  bool _refreshing = false;
  bool _refreshAgain = false;
  bool _offline = false;
  Object? _error;
  List<String> _unreachableClusters = const [];
  bool _partial = false;
  String _query = '';
  ServerFilters _filters = const ServerFilters();
  bool _disposed = false;

  /// True until the first answer (or failure) after opening.
  bool get loading => !_loadedOnce;
  bool get refreshing => _refreshing;

  /// The panel could not be reached: the list is the last known one.
  bool get offline => _offline;

  /// Another failure of the last refresh (not offline, not signed out).
  Object? get error => _error;
  DateTime? get fetchedAt => _fetchedAt;
  List<String> get unreachableClusters => _unreachableClusters;

  /// The list is incomplete for a reason that names no cluster (a limit or
  /// a failed discovery).
  bool get partial => _partial;
  List<ServerItem> get items => _items;
  String get query => _query;
  ServerFilters get filters => _filters;

  /// [items] narrowed by the filters and the search text on name and game.
  List<ServerItem> get visible => [
    for (final s in _items)
      if (_filters.matches(s) && _matchesQuery(s)) s,
  ];

  /// Servers matching the filters and [query], with one filter replaced by
  /// [filters]: what "Show N servers" of a filter sheet counts.
  int countWith(ServerFilters filters) =>
      _items.where((s) => filters.matches(s) && _matchesQuery(s)).length;

  bool _matchesQuery(ServerItem s) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return s.name.toLowerCase().contains(q) ||
        s.game.toLowerCase().contains(q) ||
        (s.server?.templateName.toLowerCase().contains(q) ?? false);
  }

  void setFilters(ServerFilters filters) {
    _filters = filters;
    _notify();
  }

  void search(String text) {
    if (text == _query) return;
    _query = text;
    _notify();
  }

  Future<void> refresh() async {
    if (_disposed) return;
    if (_refreshing) {
      // Honoured when the read in flight ends.
      _refreshAgain = true;
      return;
    }
    _refreshAgain = false;
    _refreshing = true;
    _notify();
    try {
      final fleet = await _client.fleetServers();
      final now = DateTime.now();
      // Issues with a cluster name keep that cluster's (or namespace's)
      // servers, except `forbidden` ones: servers the user may no longer see
      // are dropped. Only `unavailable` ones are shown as unreachable clusters.
      final unreachable = <String>{
        for (final i in fleet.issues)
          if (i.code == 'unavailable' && i.cluster.isNotEmpty) i.cluster,
      };
      final keptClusters = <String>{
        for (final i in fleet.issues)
          if (i.code != 'forbidden' &&
              i.cluster.isNotEmpty &&
              (i.namespace ?? '').isEmpty)
            i.cluster,
      };
      final keptNamespaces = <(String, String)>{
        for (final i in fleet.issues)
          if (i.code != 'forbidden' &&
              i.cluster.isNotEmpty &&
              (i.namespace ?? '').isNotEmpty)
            (i.cluster, i.namespace!),
      };
      final partial = fleet.issues.any(
        (i) => i.code == 'limit' || i.cluster.isEmpty,
      );
      final fresh = [for (final s in fleet.items) ServerItem.fromFleet(s)];
      final seen = {for (final s in fresh) s.target};
      // Servers of a cluster that did not answer keep their place, as
      // Unknown, from the last known list.
      final kept = [
        for (final s in _items)
          if ((keptClusters.contains(s.cluster) ||
                  keptNamespaces.contains((s.cluster, s.target.namespace))) &&
              !seen.contains(s.target))
            ServerItem(
              target: s.target,
              game: s.game,
              state: ServerState.unknown,
              playersMax: s.playersMax,
              server: s.server,
            ),
      ];
      _items = [...fresh, ...kept]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      _unreachableClusters = unreachable.toList()..sort();
      _partial = partial;
      _fetchedAt = now;
      _offline = false;
      _error = null;
      _cache = [
        for (final s in fresh) s.toCache(),
        for (final s in kept) _cachedOf(s),
      ];
      await _panels.saveServers(connection.panelId, _cache, now);
    } on SignedOut {
      await _panels.markSignedOut(connection.panelId);
    } on CannotReachPanel {
      _offline = true;
      _error = null;
    } on PanelException catch (e) {
      _offline = false;
      _error = e;
    } finally {
      _loadedOnce = true;
      _refreshing = false;
      _notify();
      if (_refreshAgain && !_disposed) {
        _refreshAgain = false;
        unawaited(refresh());
      }
    }
  }

  /// Keeps the last known state of a server whose cluster did not answer.
  CachedServer _cachedOf(ServerItem item) {
    final old = _cache
        .where(
          (c) =>
              c.cluster == item.cluster &&
              c.namespace == item.target.namespace &&
              c.name == item.name,
        )
        .firstOrNull;
    return old ?? item.toCache();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _open.remove(this);
    _client.close();
    super.dispose();
  }
}
