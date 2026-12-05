import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../core/storage/panel_connection.dart';
import '../../core/storage/panel_store.dart';
import '../../core/storage/token_store.dart';
import 'current_panel.dart';

/// One stored panel and whether this phone holds a session for it.
class PanelEntry {
  const PanelEntry({required this.connection, required this.signedIn});

  final PanelConnection connection;
  final bool signedIn;

  String get id => connection.panelId;
}

/// What the app shows at its root.
enum RootView { loading, addPanel, signIn, servers }

/// The panels on this phone and the one shown now. Owns the [PanelStore]
/// and decides the root screen: no panel gives Add panel, a panel without a
/// token gives Sign in, else Servers.
class PanelsController extends ChangeNotifier {
  PanelsController({
    required this._store,
    required this._current,
    this.onServersSaved,
  });

  final PanelStore _store;
  final CurrentPanelFile _current;

  /// Called after the last known server list of a panel was kept (the home
  /// screen widgets show it).
  final VoidCallback? onServersSaved;

  bool _loaded = false;
  bool _disposed = false;
  List<PanelEntry> _panels = const [];
  String? _currentId;
  final Set<String> _sessionEnded = <String>{};

  List<PanelEntry> get panels => _panels;

  PanelEntry? get current =>
      _panels.where((p) => p.id == _currentId).firstOrNull;

  /// True when [panelId] was signed out by the panel (a `401`) while the app
  /// ran: the sign-in screen then says the session ended.
  bool sessionEnded(String panelId) => _sessionEnded.contains(panelId);

  RootView get rootView {
    if (!_loaded) return RootView.loading;
    final panel = current;
    if (panel == null) return RootView.addPanel;
    return panel.signedIn ? RootView.servers : RootView.signIn;
  }

  /// Identity of the root screen: changes when another screen or panel is
  /// shown at the root.
  String get rootKey => '${rootView.name}:${current?.id ?? ''}';

  /// Reads the stored panels. A storage failure leaves the list empty (Add
  /// panel), it never stops the app.
  Future<void> load() async {
    await _reload();
    try {
      _currentId = await _current.read();
    } on Object {
      _currentId = null;
    }
    if (current == null && _panels.isNotEmpty) _currentId = _panels.first.id;
    _loaded = true;
    _notify();
  }

  Future<void> _reload() async {
    try {
      final list = await _store.list();
      _panels = [
        for (final conn in list)
          PanelEntry(
            connection: conn,
            signedIn: (await _store.session(conn.panelId)) != null,
          ),
      ];
    } on Object {
      _panels = const [];
    }
  }

  /// Shows [panelId] at the root.
  Future<void> select(String panelId) async {
    _currentId = panelId;
    _notify();
    await _saveCurrent();
  }

  Future<void> _saveCurrent() async {
    try {
      await _current.write(_currentId);
    } on Object {
      // Only the choice of panel at the next start is lost.
    }
  }

  /// A client for [connection]; the caller closes it.
  PanelClient clientFor(PanelConnection connection) =>
      PanelClient.forPanel(_store, connection);

  /// Stores the session of a sign-in and shows that panel. For a new
  /// address ([existing] null) a new panel entry is made.
  Future<void> completeSignIn({
    required String address,
    required String accountName,
    required String instanceName,
    required PanelSession session,
    String username = '',
    PanelConnection? existing,
    PinnedCertificate? trustedCertificate,
  }) async {
    // The edge build keeps the certificate the user chose to trust; release
    // builds never store one.
    final pin = edgeBuild ? trustedCertificate : null;
    final PanelConnection conn;
    if (existing != null) {
      conn = existing.copyWith(
        accountName: accountName,
        instanceName: instanceName,
        username: username,
        trustedCertificate: pin ?? existing.trustedCertificate,
      );
      await _store.update(conn, session: session);
    } else {
      conn = PanelConnection(
        panelId: _newPanelId(),
        address: address,
        accountName: accountName,
        instanceName: instanceName,
        username: username,
        trustedCertificate: pin,
      );
      await _store.add(conn, session: session);
    }
    _sessionEnded.remove(conn.panelId);
    await _reload();
    _currentId = conn.panelId;
    _notify();
    await _saveCurrent();
  }

  /// The panel answered `401`: its session is already wiped by the client
  /// ([PanelClient.onSignedOut]); show its sign-in screen.
  Future<void> markSignedOut(String panelId) async {
    _sessionEnded.add(panelId);
    await _reload();
    _notify();
  }

  /// Signs out of [panelId] on the panel (best effort) and wipes its session;
  /// the panel stays on the phone and shows its sign-in screen.
  Future<void> signOut(String panelId) async {
    final entry = _panels.where((p) => p.id == panelId).firstOrNull;
    if (entry == null) return;
    final client = clientFor(entry.connection);
    Object? wipeError;
    StackTrace? wipeTrace;
    try {
      await client.signOut();
    } on PanelException {
      // The panel ends the session at its 12 hour expiry.
    } on Object catch (e, st) {
      // The stored session could not be wiped: the caller is told.
      wipeError = e;
      wipeTrace = st;
    } finally {
      client.close();
    }
    _sessionEnded.remove(panelId);
    await _reload();
    _notify();
    final failure = wipeError;
    if (failure != null) {
      Error.throwWithStackTrace(failure, wipeTrace ?? StackTrace.current);
    }
  }

  final Map<String, Future<void>> _updates = <String, Future<void>>{};

  /// Changes the stored connection of [panelId] with [change], applied to the
  /// newest stored connection. Updates of one panel run one after the other,
  /// so a slow write never overwrites what a later one saved. [skip] says
  /// the change is already there. Best effort: a removed panel or a disk
  /// that refuses leave things as they are.
  Future<void> _update(
    String panelId,
    PanelConnection Function(PanelConnection) change, {
    bool Function(PanelConnection)? skip,
    bool notify = false,
  }) async {
    final previous = _updates[panelId];
    final done = Completer<void>();
    final tail = done.future;
    _updates[panelId] = tail;
    try {
      // The queue entry never fails: it completes when the update ends.
      if (previous != null) await previous;
      await _updateNow(panelId, change, skip, notify);
    } finally {
      done.complete();
      if (identical(_updates[panelId], tail)) {
        // The removed entry is [tail], already complete.
        unawaited(_updates.remove(panelId));
      }
    }
  }

  Future<void> _updateNow(
    String panelId,
    PanelConnection Function(PanelConnection) change,
    bool Function(PanelConnection)? skip,
    bool notify,
  ) async {
    final entry = _panels.where((p) => p.id == panelId).firstOrNull;
    if (entry == null) return;
    if (skip != null && skip(entry.connection)) return;
    final conn = change(entry.connection);
    try {
      await _store.update(conn);
    } on Object {
      return; // removed meanwhile, or the disk refused: best effort
    }
    // The panel may have been removed while the write ran.
    if (!_panels.any((p) => p.id == panelId)) return;
    _panels = [
      for (final p in _panels)
        p.id == panelId
            ? PanelEntry(connection: conn, signedIn: p.signedIn)
            : p,
    ];
    if (notify) _notify();
  }

  /// Keeps the last known server list of [panelId] for offline display.
  Future<void> saveServers(
    String panelId,
    List<CachedServer> servers,
    DateTime fetchedAt,
  ) async {
    await _update(
      panelId,
      (c) => c.copyWith(servers: servers, serversFetchedAt: fetchedAt),
    );
    onServersSaved?.call();
  }

  /// Reads the stored panels again (a background task may have kept a newer
  /// server list) and tells the listeners.
  Future<void> reloadFromStore() async {
    await _reload();
    _notify();
  }

  /// Keeps the accent colours of [panelId] (`[light, dark]` ARGB values, or
  /// empty for the app's own colour) and redraws the app with them.
  Future<void> saveAccent(String panelId, List<int> colors) => _update(
    panelId,
    (c) => c.copyWith(accentColors: colors),
    skip: (c) {
      final old = c.accentColors;
      return old.length == colors.length &&
          [for (var i = 0; i < old.length; i++) old[i] == colors[i]]
              .every((e) => e);
    },
    notify: true,
  );

  /// Edge build only: trusts [certificate] for the stored panel [panelId]
  /// (its certificate changed and the user chose to trust the new one on
  /// Add panel). Does nothing in release builds.
  Future<void> trustCertificate(
    String panelId,
    PinnedCertificate certificate,
  ) async {
    if (!edgeBuild) return;
    await _update(
      panelId,
      (c) => c.copyWith(trustedCertificate: certificate),
      skip: (c) => c.trustedCertificate == certificate,
      notify: true,
    );
  }

  /// Signs out on the panel (best effort), then wipes the panel from the
  /// phone. The next panel is shown when [panelId] was current.
  Future<void> remove(String panelId) async {
    final entry = _panels.where((p) => p.id == panelId).firstOrNull;
    if (entry == null) return;
    if (entry.signedIn) {
      final client = clientFor(entry.connection);
      try {
        // Best effort: signOut ignores panel failures itself; a failure to
        // wipe the stored session is covered by remove() below.
        await client.signOut();
      } on Object {
        // The panel ends the session at its 12 hour expiry.
      } finally {
        client.close();
      }
    }
    await _store.remove(panelId);
    _sessionEnded.remove(panelId);
    await _reload();
    if (_currentId == panelId || current == null) {
      _currentId = _panels.isEmpty ? null : _panels.first.id;
      await _saveCurrent();
    }
    _notify();
  }

  /// The stored panel with [address], if any.
  PanelEntry? byAddress(String address) =>
      _panels.where((p) => p.connection.address == address).firstOrNull;

  static String _newPanelId() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
