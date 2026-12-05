import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import 'server_controller.dart';

/// What happened to a request for a manual backup.
enum BackupStart { started, noDestination, failed }

/// The Backups tab of one server: the backups of this server (newest
/// first) and "Back up now". The destination comes from the newest backup
/// of the server (`spec.repoRef.name`), because the app does not read the
/// panel's destinations; a server with no backup yet is sent to the
/// dashboard.
class BackupsController extends ChangeNotifier {
  BackupsController({required this._client, required this._server});

  final PanelClient _client;
  final ServerController _server;

  List<Backup> _backups = const [];
  Object? _error;
  bool _loaded = false;
  bool _fetching = false;
  bool _refreshAgain = false;
  bool _starting = false;
  bool _active = false;
  bool _disposed = false;
  Timer? _timer;

  List<Backup> get backups => _backups;
  Object? get error => _error;
  bool get loading => !_loaded;
  bool get starting => _starting;

  bool get canCreate => _server.can(ServerActions.backupsCreate);

  /// A backup of this server is pending or running.
  bool get running =>
      _backups.any((b) => b.phase == 'Running' || b.phase == 'Pending');

  /// The destination of the newest backup that names one.
  String? get destination =>
      _backups.map((b) => b.repoName).whereType<String>().firstOrNull;

  void setActive(bool active) {
    if (_active == active) return;
    _active = active;
    _timer?.cancel();
    _timer = null;
    if (active) {
      unawaited(refresh());
    }
  }

  void _schedule() {
    _timer?.cancel();
    _timer = null;
    if (!_active || _disposed) return;
    _timer = Timer(
      running ? const Duration(seconds: 5) : const Duration(seconds: 30),
      () => unawaited(refresh()),
    );
  }

  Future<void> refresh() async {
    if (_disposed) return;
    if (_fetching) {
      // Honoured when the read in flight ends, so the refresh after "Back up
      // now" is not lost.
      _refreshAgain = true;
      return;
    }
    _fetching = true;
    _refreshAgain = false;
    try {
      final all = await _client.backups(_server.target);
      _backups = [
        for (final b in all)
          if (b.serverName == _server.target.name) b,
      ]..sort((a, b) => _time(b).compareTo(_time(a)));
      _error = null;
    } on SignedOut {
      await _server.signOut();
    } on ApiError catch (e) {
      _error = e;
      if (e.isForbidden || e.isNotFoundOrHidden) {
        unawaited(_server.stillCan(ServerActions.backupsView));
      }
    } on PanelException catch (e) {
      _error = e;
    } finally {
      _loaded = true;
      _fetching = false;
      _notify();
      _schedule();
      if (_refreshAgain && !_disposed) {
        _refreshAgain = false;
        unawaited(refresh());
      }
    }
  }

  static DateTime _time(Backup b) =>
      b.createdAt ?? b.startedAt ?? DateTime.fromMillisecondsSinceEpoch(0);

  /// Starts a manual backup.
  Future<BackupStart> backUpNow() async {
    final target = destination;
    if (target == null) return BackupStart.noDestination;
    if (_starting) return BackupStart.failed;
    _starting = true;
    _notify();
    try {
      await _client.createBackup(_server.target, destination: target);
      _starting = false;
      await refresh();
      return BackupStart.started;
    } on SignedOut {
      await _server.signOut();
      return BackupStart.failed;
    } on PanelException catch (e) {
      _error = null;
      if (e is ApiError && (e.isForbidden || e.isNotFoundOrHidden)) {
        unawaited(_server.stillCan(ServerActions.backupsCreate));
      }
      return BackupStart.failed;
    } finally {
      _starting = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
