import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'panel_connection.dart';
import 'token_store.dart';

/// Thrown for an unknown panel id or one that is already stored.
class PanelStoreException implements Exception {
  const PanelStoreException(this.message);
  final String message;

  @override
  String toString() => 'PanelStoreException: $message';
}

/// Panels known to this device. Each panel owns one folder in app-private
/// storage (`panels/<panelId>/`) holding `connection.json`, `cache/` and
/// `widgets/` (widget snapshots); its session is in the secure store.
///
/// Before [remove], a caller should run `PanelClient.signOut()` as a
/// best-effort step (ignoring a `PanelException`), so the panel ends the
/// session at once instead of at its 12 hour expiry. [remove] wipes only
/// what this store owns: widget snapshots written by the home-widget plugin
/// to its own preferences are not under `panels/<id>/` and must be cleared by
/// the code that writes them.
class PanelStore {
  PanelStore({this._tokens = const SecureTokenStore(), this._root});

  static final RegExp _idPattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');
  static const String _connectionFile = 'connection.json';

  final TokenStore _tokens;
  final Directory? _root;

  Future<Directory> _panelsDir() async {
    final base = _root ?? await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'panels'));
    if (!await dir.exists()) {
      // First start: sessions left in the keychain by an earlier install (iOS
      // keeps them across uninstall) belong to no panel.
      await _tokens.clearAll();
    }
    return dir.create(recursive: true);
  }

  Future<Directory> _panelDir(String panelId) async {
    if (!_idPattern.hasMatch(panelId)) {
      throw PanelStoreException('invalid panel id');
    }
    return Directory(p.join((await _panelsDir()).path, panelId));
  }

  /// Folder for cached data of [panelId].
  Future<Directory> cacheDir(String panelId) async =>
      Directory(p.join((await _panelDir(panelId)).path, 'cache'));

  /// Folder for widget snapshot files of [panelId].
  Future<Directory> widgetsDir(String panelId) async =>
      Directory(p.join((await _panelDir(panelId)).path, 'widgets'));

  Future<List<PanelConnection>> list() async {
    final panels = await _panelsDir();
    final out = <PanelConnection>[];
    await for (final entry in panels.list()) {
      if (entry is! Directory) continue;
      final id = p.basename(entry.path);
      if (!_idPattern.hasMatch(id)) continue;
      try {
        final conn = await get(id);
        if (conn != null) out.add(conn);
      } on Object {
        // One unreadable connection file must not hide the other panels.
        continue;
      }
    }
    out.sort((a, b) => a.panelId.compareTo(b.panelId));
    return out;
  }

  Future<PanelConnection?> get(String panelId) async {
    final file = File(p.join((await _panelDir(panelId)).path, _connectionFile));
    if (!await file.exists()) return null;
    final decoded = jsonDecode(await file.readAsString());
    return PanelConnection.fromJson((decoded as Map<Object?, Object?>).cast());
  }

  /// The session of [panelId], or null when none is stored.
  Future<PanelSession?> session(String panelId) => _tokens.read(panelId);

  Future<void> add(
    PanelConnection connection, {
    required PanelSession session,
  }) async {
    if (await get(connection.panelId) != null) {
      throw PanelStoreException('panel already exists');
    }
    await _tokens.write(connection.panelId, session);
    try {
      await _write(connection);
    } on Object {
      await _tokens.delete(connection.panelId);
      rethrow;
    }
  }

  /// Replaces the stored connection; also replaces the session when given.
  /// The address cannot change while keeping the old session: a changed
  /// address needs a new [session] (sign in again), or a new panel entry.
  Future<void> update(
    PanelConnection connection, {
    PanelSession? session,
  }) async {
    final existing = await get(connection.panelId);
    if (existing == null) throw PanelStoreException('unknown panel');
    // A panel removed meanwhile must not get its folder back.
    if (existing.address != connection.address && session == null) {
      throw PanelStoreException('address changed: sign in again');
    }
    if (session != null) await _tokens.write(connection.panelId, session);
    await _write(connection, create: false);
  }

  /// Deletes only the session of [panelId] (a `401`): the panel entry stays so
  /// the app can show its sign-in screen.
  Future<void> signOut(String panelId) async {
    await _panelDir(panelId);
    await _tokens.delete(panelId);
  }

  /// Wipes session, connection file, cached data and widget snapshots.
  Future<void> remove(String panelId) async {
    final dir = await _panelDir(panelId);
    Object? failure;
    StackTrace? trace;
    try {
      await _tokens.delete(panelId);
    } on Object catch (e, s) {
      failure = e;
      trace = s;
    }
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } on Object catch (e, s) {
      failure ??= e;
      trace ??= s;
    }
    if (failure != null) Error.throwWithStackTrace(failure, trace!);
  }

  Future<void> _write(PanelConnection connection, {bool create = true}) async {
    final dir = await _panelDir(connection.panelId);
    if (create) await dir.create(recursive: true);
    final target = File(p.join(dir.path, _connectionFile));
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(jsonEncode(connection.toJson()), flush: true);
    await tmp.rename(target.path);
  }
}
