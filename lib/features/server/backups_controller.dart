import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import 'server_controller.dart';

/// What happened to a request for a manual backup.
enum BackupStart { started, noDestination, failed }

/// The Backups tab of one server: the backups of this server (newest
/// first, each with its raw object for the details screen), its schedule
/// (`GET /schedules`, with `schedules.view`), the destinations (`GET
/// /backup-destinations`; when they cannot be read, the destination of the
/// newest backup) and a restore of the server that is running (`GET
/// /restores`, with `restores.view`), and "Back up now".
class BackupsController extends ChangeNotifier {
  BackupsController({required this._client, required this._server});

  final PanelClient _client;
  final ServerController _server;

  List<Backup> _backups = const [];
  Map<String, J> _raw = const {};
  J? _scheduleObj;
  List<String>? _destinations;
  J? _restoring;
  Object? _error;
  bool _loaded = false;
  bool _fetching = false;
  bool _refreshAgain = false;
  bool _starting = false;
  bool _active = false;
  bool _disposed = false;
  Timer? _timer;

  List<Backup> get backups => _backups;

  /// The raw `Backup` object of [b].
  J raw(Backup b) => _raw[b.name] ?? J.none;

  /// The server's first backup schedule, when it has one.
  J? get schedule => _scheduleObj;

  /// A restore of this server that is running (the tab shows a banner and
  /// no buttons).
  J? get restoring => _restoring;
  ServerTarget get target => _server.target;
  String? get templateName => _server.server?.templateName;
  bool can(String action) => _server.can(action);
  Object? get error => _error;
  bool get loading => !_loaded;
  bool get starting => _starting;

  /// Why the last [backUpNow] failed, when the panel was asked.
  PanelException? get startError => _startError;
  PanelException? _startError;

  bool get canCreate => _server.can(ServerActions.backupsCreate);

  /// A backup of this server is pending or running.
  bool get running =>
      _backups.any((b) => b.phase == 'Running' || b.phase == 'Pending');

  /// The destination of the newest backup that names one.
  String? get destination =>
      _backups.map((b) => b.repoName).whereType<String>().firstOrNull;

  /// Where a backup may go: the panel's destinations, or the destination of
  /// the newest backup when they cannot be read.
  List<String> get destinations => _destinations ?? [?destination];

  void setActive(bool active) {
    if (_active == active) return;
    _active = active;
    _timer?.cancel();
    _timer = null;
    if (active) {
      unawaited(refresh());
    }
  }

  void _schedulePoll() {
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
      final target = _server.target;
      final answer = await _client.call('GET', '/backups', query: target.query);
      final mine = [
        for (final j in answer.items)
          if (j.at('spec.serverRef.name').s == target.name) j,
      ];
      _raw = {for (final j in mine) j.at('metadata.name').s: j};
      _backups = [for (final j in mine) Backup.fromJson(JsonObject.of(j.raw))]
        ..sort((a, b) => _time(b).compareTo(_time(a)));
      _error = null;
      await _readExtras(target);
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
      _schedulePoll();
      if (_refreshAgain && !_disposed) {
        _refreshAgain = false;
        unawaited(refresh());
      }
    }
  }

  /// The schedule, destinations and restores; each is left out when it
  /// cannot be read.
  Future<void> _readExtras(ServerTarget target) async {
    Future<J?> read(String path) async {
      try {
        return await _client.call('GET', path, query: target.query);
      } on ApiError {
        return null;
      }
    }

    if (_server.can(ServerActions.schedulesView)) {
      final s = await read('/schedules');
      _scheduleObj = s?.items
          .where((j) => j.at('spec.serverRef.name').s == target.name)
          .firstOrNull;
    }
    final d = await read('/backup-destinations');
    _destinations = d == null ? null : [for (final j in d.items) j['name'].s];
    if (_server.can(ServerActions.restoresView)) {
      final r = await read('/restores');
      _restoring = r?.items
          .where(
            (j) =>
                j.at('spec.serverRef.name').s == target.name &&
                const {
                  'Pending',
                  'Suspending',
                  'Running',
                  'Resuming',
                }.contains(j.at('status.phase').s),
          )
          .firstOrNull;
    }
  }

  static DateTime _time(Backup b) =>
      b.createdAt ?? b.startedAt ?? DateTime.fromMillisecondsSinceEpoch(0);

  /// Starts a manual backup.
  Future<BackupStart> backUpNow(String? to) async {
    final target = to ?? destination;
    if (target == null) return BackupStart.noDestination;
    _startError = null;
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
      _startError = e;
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
