import 'dart:convert';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../core/i18n/translator.dart';
import '../../core/storage/panel_connection.dart';
import '../../core/storage/panel_store.dart';
import '../../ui/components/state_chip.dart';
import '../servers/server_item.dart';
import 'widget_snapshot.dart';
import 'widget_storage.dart';

/// Keeps the home-screen widget snapshots in step with the panels on the
/// phone (FR-029 to FR-033). The widgets only display: this class is the
/// only writer of what they show.
///
/// Two ways in. [publish] writes what the app already knows (its cached
/// server list and the stored session of every panel) and needs no network:
/// the app calls it after each list it read and whenever a panel is signed
/// in, out or removed. [refreshAll] asks every signed-in panel for its list
/// and is what the periodic background task, and the app on open, run.
///
/// Nothing of a panel stays in the widget storage once it is signed out
/// (the snapshot says `sign_in` and holds no server) or removed (the
/// snapshot is deleted).
class WidgetSync {
  WidgetSync({required this._store, required this._storage});

  final PanelStore _store;
  final WidgetStorage _storage;

  /// Writes the snapshots of [panels] from what the phone holds, deletes the
  /// snapshots of panels that are gone and asks the platform to redraw.
  ///
  /// Whether a panel is signed in is read from the stored session. A
  /// signed-in panel whose list was never read has no snapshot; the widgets
  /// then say so. A snapshot that a refresh wrote at the same time as the
  /// stored list or later keeps its status and its access gaps (the app's
  /// cached list says nothing about them); only newer data replaces them.
  Future<void> publish({
    required List<PanelConnection> panels,
    required Translator translator,
  }) async {
    final previous = await _previousPanels();
    for (final conn in panels) {
      final fetched = conn.serversFetchedAt;
      if (await _store.session(conn.panelId) == null) {
        await _write(
          WidgetSnapshot.of(
            conn,
            status: WidgetStatus.signIn,
            translator: translator,
          ),
        );
      } else if (fetched != null) {
        final last = await _lastSnapshot(conn.panelId);
        final keepLast =
            last != null &&
            last.status != WidgetStatus.signIn &&
            last.fetchedAt != null &&
            !last.fetchedAt!.isBefore(fetched);
        await _write(
          WidgetSnapshot.of(
            conn,
            status: keepLast ? last.status : WidgetStatus.ok,
            translator: translator,
            servers: conn.servers,
            fetchedAt: keepLast ? last.fetchedAt : fetched,
            noAccess: keepLast ? last.noAccess : const <WidgetAccessGap>[],
          ),
        );
      } else {
        // Signed in but no list read yet: a snapshot of an earlier sign-out
        // must not stay.
        await _storage.remove(WidgetKeys.snapshot(conn.panelId));
      }
    }
    await _finish(panels, previous, translator);
  }

  /// The status, time and access gaps of the snapshot written last, or null.
  Future<
    ({
      WidgetStatus status,
      DateTime? fetchedAt,
      List<WidgetAccessGap> noAccess,
    })?
  >
  _lastSnapshot(String panelId) async {
    try {
      final text = await _storage.read(WidgetKeys.snapshot(panelId));
      if (text == null) return null;
      final json = jsonDecode(text);
      if (json is! Map<Object?, Object?>) return null;
      final status = WidgetStatus.values
          .where((s) => s.wire == json['status'])
          .firstOrNull;
      if (status == null) return null;
      final at = json['fetchedAt'];
      final gaps = json['noAccess'];
      return (
        status: status,
        fetchedAt: at is int ? DateTime.fromMillisecondsSinceEpoch(at) : null,
        noAccess: [
          if (gaps is List<Object?>)
            for (final g in gaps)
              if (g is Map<Object?, Object?> &&
                  g['cluster'] is String &&
                  g['namespace'] is String)
                WidgetAccessGap(
                  cluster: g['cluster']! as String,
                  namespace: g['namespace']! as String,
                ),
        ],
      );
    } on Object {
      return null;
    }
  }

  /// Reads the server list of every signed-in panel and writes the
  /// snapshots. Does nothing when no widget is on a home screen. Returns the
  /// number of widgets found (so a caller can stop its schedule at zero).
  Future<int> refreshAll({required Translator translator}) async {
    final count = await _storage.installed();
    if (count == 0) return 0;
    final previous = await _previousPanels();
    final panels = await _store.list();
    for (final conn in panels) {
      await _write(await _refreshPanel(conn, translator));
    }
    await _finish(panels, previous, translator);
    return count;
  }

  Future<WidgetSnapshot> _refreshPanel(
    PanelConnection conn,
    Translator translator,
  ) async {
    WidgetSnapshot of(
      WidgetStatus status, {
      List<CachedServer> servers = const <CachedServer>[],
      DateTime? fetchedAt,
      List<WidgetAccessGap> noAccess = const <WidgetAccessGap>[],
    }) => WidgetSnapshot.of(
      conn,
      status: status,
      translator: translator,
      servers: servers,
      fetchedAt: fetchedAt,
      noAccess: noAccess,
    );

    if (await _store.session(conn.panelId) == null) {
      return of(WidgetStatus.signIn);
    }
    final client = PanelClient.forPanel(_store, conn);
    try {
      final fleet = await client.fleetServers();
      final now = DateTime.now();
      final servers = _merge(conn.servers, fleet);
      await _remember(conn, servers, now);
      return of(
        WidgetStatus.ok,
        servers: servers,
        fetchedAt: now,
        noAccess: [
          for (final i in fleet.issues)
            if (i.code == 'forbidden' && i.cluster.isNotEmpty)
              WidgetAccessGap(cluster: i.cluster, namespace: i.namespace ?? ''),
        ],
      );
    } on SignedOut {
      return of(WidgetStatus.signIn);
    } on ApiError catch (e) {
      if (e.isForbidden) {
        return of(WidgetStatus.noAccess, fetchedAt: DateTime.now());
      }
      return of(
        WidgetStatus.unreachable,
        servers: conn.servers,
        fetchedAt: conn.serversFetchedAt,
      );
    } on PanelException {
      return of(
        WidgetStatus.unreachable,
        servers: conn.servers,
        fetchedAt: conn.serversFetchedAt,
      );
    } finally {
      client.close();
    }
  }

  /// The list of [fleet] plus, as Unknown, the servers of [previous] in a
  /// cluster or namespace the panel could not read this time (the same rule
  /// as the Servers screen).
  static List<CachedServer> _merge(
    List<CachedServer> previous,
    FleetServers fleet,
  ) {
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
    final fresh = [
      for (final s in fleet.items) ServerItem.fromFleet(s).toCache(),
    ];
    final seen = {for (final s in fresh) (s.cluster, s.namespace, s.name)};
    final kept = [
      for (final s in previous)
        if ((keptClusters.contains(s.cluster) ||
                keptNamespaces.contains((s.cluster, s.namespace))) &&
            !seen.contains((s.cluster, s.namespace, s.name)))
          CachedServer(
            cluster: s.cluster,
            namespace: s.namespace,
            name: s.name,
            uid: s.uid,
            state: ServerState.unknown.name,
            playersMax: s.playersMax,
            game: s.game,
          ),
    ];
    return [...fresh, ...kept]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// Keeps the list in the connection file too, so the app opens on it.
  Future<void> _remember(
    PanelConnection conn,
    List<CachedServer> servers,
    DateTime at,
  ) async {
    try {
      final current = await _store.get(conn.panelId);
      if (current == null) return;
      await _store.update(
        current.copyWith(servers: servers, serversFetchedAt: at),
      );
    } on Object {
      // Removed meanwhile or the disk refused: the widgets still get the
      // fresh list.
    }
  }

  Future<void> _write(WidgetSnapshot snapshot) => _storage.write(
    WidgetKeys.snapshot(snapshot.panelId),
    jsonEncode(snapshot.toJson()),
  );

  /// The panel ids of the last index written.
  Future<Set<String>> _previousPanels() async {
    try {
      final text = await _storage.read(WidgetKeys.panels);
      if (text == null) return <String>{};
      final decoded = jsonDecode(text);
      if (decoded is! List<Object?>) return <String>{};
      return {
        for (final e in decoded)
          if (e is Map<Object?, Object?> && e['id'] is String)
            e['id']! as String,
      };
    } on Object {
      return <String>{};
    }
  }

  /// Writes the index and the texts, deletes the snapshot of every panel
  /// that is no longer on the phone, then redraws the widgets.
  Future<void> _finish(
    List<PanelConnection> panels,
    Set<String> previous,
    Translator translator,
  ) async {
    final ids = {for (final p in panels) p.panelId};
    for (final gone in previous.difference(ids)) {
      await _storage.remove(WidgetKeys.snapshot(gone));
    }
    await _storage.write(
      WidgetKeys.panels,
      jsonEncode(<Object?>[
        for (final p in panels)
          WidgetPanelRef(id: p.panelId, host: p.instanceName).toJson(),
      ]),
    );
    await _storage.write(
      WidgetKeys.strings,
      jsonEncode(widgetStrings(translator)),
    );
    await _storage.reload();
  }
}
