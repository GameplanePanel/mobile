import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../panels/panels_controller.dart';
import '../servers/server_item.dart';

/// A power action of the Server screen.
enum PowerAction { start, stop, restart, wake }

/// One server: polls it every 10 seconds while the screen is visible, reads
/// what the user may do, and runs start, stop and restart.
class ServerController extends ChangeNotifier {
  ServerController({
    required this._panels,
    required this._client,
    required this.panelId,
    required this.item,
    this._offline = false,
    this._fetchedAt,
  }) : _server = item.server;

  static const Duration pollInterval = Duration(seconds: 10);

  /// A restart key is reused for a retry within this time, so the panel
  /// does not restart twice (it keeps keys for 60 seconds).
  static const Duration _restartKeyLife = Duration(seconds: 50);

  final PanelsController _panels;
  final PanelClient _client;
  final String panelId;
  final ServerItem item;

  GameServer? _server;
  ServerAccess? _access;
  bool _accessLoaded = false;
  bool _offline;
  DateTime? _fetchedAt;
  Object? _error;
  bool _gone = false;
  bool _refreshFailed = false;
  bool _refreshAgain = false;
  PowerAction? _running;
  Timer? _timer;
  bool _fetching = false;
  bool _disposed = false;
  String? _restartKey;
  DateTime? _restartKeyAt;
  PowerAction? _lastAction;
  DateTime? _lastActionAt;

  /// Called when a power action ends: [error] is null on success. The
  /// screen shows a toast for it.
  void Function(PowerAction action, Object? error)? onOutcome;

  /// The last power action the panel accepted, and when: the Overview
  /// counts the seconds of "Starting…" from it.
  PowerAction? get lastAction => _lastAction;
  DateTime? get lastActionAt => _lastActionAt;

  ServerTarget get target => item.target;
  GameServer? get server => _server;

  /// Null when the panel gives no access answer (read-only).
  ServerAccess? get access => _access;

  /// True once the access answer (or its absence) is known.
  bool get accessLoaded => _accessLoaded;
  bool get offline => _offline;

  /// The last refresh failed: what the user may do is unknown, so the
  /// power buttons stay disabled until a refresh succeeds.
  bool get refreshFailed => _refreshFailed;
  DateTime? get fetchedAt => _fetchedAt;

  /// The last failure that is not offline (an action refused, a panel
  /// error).
  Object? get error => _error;

  /// The server no longer exists or is hidden (`404`).
  bool get gone => _gone;

  /// The action in flight, if any.
  PowerAction? get running => _running;

  bool can(String action) => _access?.can(action) ?? false;

  /// Starts polling (and fetches now).
  void resume() {
    if (_gone || _disposed) return;
    _timer?.cancel();
    _timer = Timer.periodic(pollInterval, (_) => unawaited(refresh()));
    unawaited(refresh());
  }

  /// Stops polling (screen hidden or app in the background).
  void pause() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> refresh() async {
    if (_disposed) return;
    if (_fetching) {
      // Honoured in the finally of the poll in flight, so a refresh asked
      // for after an action is not lost.
      _refreshAgain = true;
      return;
    }
    _fetching = true;
    _refreshAgain = false;
    try {
      final server = await _client.server(target);
      _server = server;
      _fetchedAt = DateTime.now();
      _offline = false;
      // A refused action stays on screen until the next action.
      final previous = _error;
      if (previous is! ApiError || !previous.isForbidden) _error = null;
      // Access can change while the screen is open; it is read again on
      // every poll.
      // A failed read keeps the last good answer (the buttons are disabled
      // by [refreshFailed] meanwhile).
      final access = await _client.serverAccessOrNull(target);
      _access = access;
      _accessLoaded = true;
      _refreshFailed = false;
    } on SignedOut {
      pause();
      await _panels.markSignedOut(panelId);
    } on CannotReachPanel {
      _offline = true;
      _refreshFailed = true;
    } on ApiError catch (e) {
      _refreshFailed = true;
      if (e.isNotFoundOrHidden) {
        _gone = true;
        pause();
      } else {
        _error = e;
      }
    } on PanelException catch (e) {
      _refreshFailed = true;
      _error = e;
    } finally {
      _fetching = false;
      _notify();
      if (_refreshAgain && !_gone && !_disposed) {
        _refreshAgain = false;
        unawaited(refresh());
      }
    }
  }

  Future<void> run(PowerAction action) async {
    if (_running != null || _offline) return;
    _running = action;
    _error = null;
    _notify();
    try {
      switch (action) {
        case PowerAction.wake:
          await _client.wakeServer(target);
        case PowerAction.start:
          await _client.startServer(target);
        case PowerAction.stop:
          await _client.stopServer(target);
        case PowerAction.restart:
          await _client.restartServer(target, idempotencyKey: _keyForRestart());
          _restartKey = null;
      }
      _running = null;
      _lastAction = action;
      _lastActionAt = DateTime.now();
      onOutcome?.call(action, null);
      await refresh();
    } on SignedOut {
      await _panels.markSignedOut(panelId);
    } on CannotReachPanel catch (e) {
      // The restart key is kept: a retry soon after is not a second
      // restart.
      _offline = true;
      onOutcome?.call(action, e);
    } on ApiError catch (e) {
      _restartKey = null;
      if (e.isNotFoundOrHidden) {
        _gone = true;
      } else {
        // A refused action is shown as a toast, not as a banner.
        if (!e.isForbidden) _error = e;
        onOutcome?.call(action, e);
      }
      if (e.isForbidden) unawaited(refresh());
    } on PanelException catch (e) {
      _error = e;
      onOutcome?.call(action, e);
    } finally {
      _running = null;
      _notify();
    }
  }

  /// The panel ended this session (a `401` somewhere else than a refresh).
  Future<void> signOut() => _panels.markSignedOut(panelId);

  /// Reads the access again and tells whether [action] is still allowed;
  /// a live view that the panel closed asks this before it reconnects.
  /// An unreachable panel gives true (try again later).
  Future<bool> stillCan(String action) async {
    try {
      final access = await _client.serverAccessOrNull(target);
      if (_disposed) return false;
      _access = access;
      _accessLoaded = true;
      _notify();
      return access?.can(action) ?? false;
    } on SignedOut {
      await _panels.markSignedOut(panelId);
      return false;
    } on ApiError catch (e) {
      if (e.isNotFoundOrHidden) {
        _gone = true;
        _notify();
        return false;
      }
      return true;
    } on PanelException {
      return true;
    }
  }

  String _keyForRestart() {
    final now = DateTime.now();
    final at = _restartKeyAt;
    if (_restartKey == null ||
        at == null ||
        now.difference(at) > _restartKeyLife) {
      final random = Random.secure();
      _restartKey = [
        for (var i = 0; i < 16; i++)
          random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ].join();
      _restartKeyAt = now;
    }
    return _restartKey!;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    pause();
    _client.close();
    super.dispose();
  }
}
