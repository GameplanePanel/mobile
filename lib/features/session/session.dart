import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../core/storage/panel_connection.dart';
import '../panels/panels_controller.dart';

/// What the signed-in user may do outside a server, from the role
/// permissions of `GET /users/me` (`can` in the dashboard's
/// `web/src/lib/auth.ts`). Inside a server the app follows the server's
/// `availableActions` instead.
class Perms {
  const Perms(this.user);

  final PanelUser? user;

  /// True once `/users/me` answered.
  bool get known => user != null;

  /// The full administrator (`*` everywhere).
  bool get fullAdmin => global('*');

  static bool _has(List<String>? set, String perm) =>
      set != null && (set.contains('*') || set.contains(perm));

  /// A control-plane permission (users, roles, configuration, audit): the
  /// primary administrator, or [perm] cluster-wide on the panel's own
  /// cluster.
  bool global(String perm) {
    final u = user;
    if (u == null) return false;
    final byCluster = u.permissionsByCluster;
    if (byCluster.isEmpty) return _has(u.permissions['*'], perm);
    if (byCluster['*']?['*']?.contains('*') ?? false) return true;
    if (perm == '*') return false;
    return _has(byCluster['local']?['*'], perm) ||
        (byCluster['*']?['*']?.contains(perm) ?? false);
  }

  /// [perm] in at least one cluster and namespace (a row or a button that
  /// leads to places the panel filters itself).
  bool any(String perm) {
    final u = user;
    if (u == null) return false;
    for (final set in u.permissions.values) {
      if (_has(set, perm)) return true;
    }
    for (final cluster in u.permissionsByCluster.values) {
      for (final set in cluster.values) {
        if (_has(set, perm)) return true;
      }
    }
    return false;
  }

  /// [perm] cluster-wide on at least one cluster (the DNS pages need `*`
  /// cluster-wide on the cluster they act on).
  bool anyClusterWide(String perm) {
    final u = user;
    if (u == null) return false;
    final byCluster = u.permissionsByCluster;
    if (byCluster.isEmpty) return _has(u.permissions['*'], perm);
    return byCluster.values.any((c) => _has(c['*'], perm));
  }

  /// [perm] in [namespace] of [cluster], or cluster-wide there.
  bool inScope(String perm, {required String cluster, String? namespace}) {
    final u = user;
    if (u == null) return false;
    final byCluster = u.permissionsByCluster;
    if (byCluster.isEmpty) {
      return _has(u.permissions['*'], perm) ||
          (namespace != null && _has(u.permissions[namespace], perm));
    }
    for (final ck in [cluster, '*']) {
      final c = byCluster[ck];
      if (c == null) continue;
      if (_has(c['*'], perm)) return true;
      if (namespace != null && _has(c[namespace], perm)) return true;
    }
    return false;
  }
}

/// The signed-in panel shown at the root: one shared client for the screens
/// of the round-3 design, the user from `GET /users/me` and the
/// [Perms] that gate the pages outside a server. Rebound by the app when
/// the root panel changes.
class PanelSession extends ChangeNotifier {
  PanelSession({required this._panels});

  final PanelsController _panels;
  PanelConnection? _connection;
  PanelClient? _client;
  String _key = '';
  PanelUser? _user;
  Object? _error;
  bool _loading = false;
  bool _disposed = false;

  PanelConnection? get connectionOrNull => _connection;

  /// The panel's connection; only read while a panel is signed in.
  PanelConnection get connection => _connection!;

  /// The shared client; only read while a panel is signed in.
  PanelClient get client => _client!;

  bool get bound => _client != null;
  PanelUser? get user => _user;
  Object? get error => _error;
  bool get loading => _loading;
  Perms get perms => Perms(_user);

  /// The host name of the panel ("homelab.example.net").
  String get host {
    final c = _connection;
    if (c == null) return '';
    return Uri.tryParse(c.address)?.host ?? c.address;
  }

  /// Follows the root panel: a new panel (or a newly trusted certificate)
  /// gets a new client and its user is read again; null unbinds.
  void bind(PanelConnection? connection) {
    final key = connection == null
        ? ''
        : '${connection.panelId}:${connection.address}:'
              '${connection.trustedCertificate?.sha256}';
    if (connection != null) _connection = connection;
    if (key == _key) return;
    _key = key;
    _client?.close();
    _client = null;
    _user = null;
    _error = null;
    if (connection == null) {
      _connection = null;
      _notify();
      return;
    }
    _client = _panels.clientFor(connection);
    _notify();
    unawaited(loadUser());
  }

  /// Reads `GET /users/me` again (the rows of More and the Home cards
  /// follow its permissions).
  Future<void> loadUser() async {
    final client = _client;
    if (client == null) return;
    _loading = true;
    _notify();
    try {
      final user = await client.me();
      if (!identical(client, _client)) return;
      _user = user;
      _error = null;
    } on Object catch (e) {
      if (!identical(client, _client)) return;
      _error = e;
      await handle(e);
    } finally {
      _loading = false;
      _notify();
    }
  }

  /// Shared handling of a failed call: a `401` shows the sign-in screen.
  Future<void> handle(Object error) async {
    final c = _connection;
    if (error is SignedOut && c != null) {
      await _panels.markSignedOut(c.panelId);
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _client?.close();
    super.dispose();
  }
}

/// Gives the [PanelSession] to every screen, pushed ones included (it sits
/// above the navigator).
class SessionScope extends InheritedNotifier<PanelSession> {
  const SessionScope({
    required PanelSession session,
    required super.child,
    super.key,
  }) : super(notifier: session);

  /// The session, rebuilding [context] when it changes.
  static PanelSession of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SessionScope>();
    assert(scope != null, 'no SessionScope above this widget');
    return scope!.notifier!;
  }

  /// The session without a dependency (for callbacks and initState).
  static PanelSession read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<SessionScope>();
    assert(scope != null, 'no SessionScope above this widget');
    return scope!.notifier!;
  }
}
