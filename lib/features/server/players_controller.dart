import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import 'server_controller.dart';

/// A moderation action on a player.
enum ModerationAction { kick, ban, unban }

/// Result of a moderation call, for the toast.
class ModerationOutcome {
  const ModerationOutcome({
    required this.action,
    required this.player,
    this.error,
  });

  final ModerationAction action;
  final String player;

  /// Null when it worked.
  final Object? error;
}

/// One row of the online list.
class OnlinePlayer {
  const OnlinePlayer({required this.name, this.detail, this.entry});

  final String name;

  /// A second line (the faction, when the game reports one).
  final String? detail;

  /// The structured roster entry, with the opaque moderation targets.
  final PlayerEntry? entry;
}

/// The Players tab of one server: the roster (`players.roster`), the count
/// (`players.count`), the ban list (`players.bans`) and kick, ban and unban.
class PlayersController extends ChangeNotifier {
  PlayersController({required this._client, required this._server}) {
    _server.addListener(_serverChanged);
  }

  static const Duration pollInterval = Duration(seconds: 15);

  final PanelClient _client;
  final ServerController _server;

  PlayerList? _list;
  List<BannedPlayer>? _banned;
  DateTime? _fetchedAt;
  Object? _error;
  bool _loaded = false;
  bool _fetching = false;
  bool _refreshAgain = false;
  bool _active = false;
  bool _disposed = false;
  bool _showBanned = false;
  String? _busy;
  Timer? _timer;

  PlayerList? get list => _list;
  List<BannedPlayer>? get banned => _banned;
  DateTime? get fetchedAt => _fetchedAt;
  Object? get error => _error;

  /// True until the first answer.
  bool get loading => !_loaded;

  /// The Banned segment is shown.
  bool get showBanned =>
      (_showBanned || (!canRoster && !canCount)) && canSeeBans;

  /// The player a moderation call is running for.
  String? get busyPlayer => _busy;

  bool get canRoster => _server.can(ServerActions.playersRoster);
  bool get canCount => _server.can(ServerActions.playersCount);
  bool get canSeeBans => _server.can(ServerActions.playersBans);
  bool get canUnban =>
      _server.can(ServerActions.playersUnban) &&
      (_list?.capabilities.unban ?? true);

  bool get canKick =>
      _server.can(ServerActions.playersKick) &&
      (_list?.capabilities.kick ?? false);
  bool get canBan =>
      _server.can(ServerActions.playersBan) &&
      (_list?.capabilities.ban ?? false);

  /// The server is running, so a roster can be read.
  bool get serverRunning {
    final server = _server.server;
    return server != null && server.phase == 'Running' && !server.asleep;
  }

  /// The online players, from the structured roster when the game gives one.
  List<OnlinePlayer> get online {
    final list = _list;
    if (list == null) return const [];
    if (list.entries.isNotEmpty) {
      return [
        for (final e in list.entries)
          OnlinePlayer(
            name: e.displayName ?? e.name ?? e.steamId ?? '',
            detail: e.faction,
            entry: e,
          ),
      ];
    }
    return [for (final n in list.players) OnlinePlayer(name: n)];
  }

  /// Called by the screen when the tab is shown or hidden.
  void setActive(bool active) {
    if (_active == active) return;
    _active = active;
    _timer?.cancel();
    _timer = null;
    if (active) {
      _timer = Timer.periodic(pollInterval, (_) => unawaited(refresh()));
      unawaited(refresh());
    }
  }

  void showSegment({required bool banned}) {
    if (_showBanned == banned) return;
    _showBanned = banned;
    _notify();
    unawaited(refresh());
  }

  void _serverChanged() {
    if (_active && !_loaded) unawaited(refresh());
    _notify();
  }

  Future<void> refresh() async {
    if (_disposed) return;
    if (_fetching) {
      // Honoured when the read in flight ends, so a refresh asked for after
      // a moderation call is not lost.
      _refreshAgain = true;
      return;
    }
    if (!serverRunning) {
      _notify();
      return;
    }
    _fetching = true;
    _refreshAgain = false;
    try {
      if (canRoster || canCount) {
        _list = await _client.players(_server.target);
      }
      if (showBanned) {
        _banned = await _client.bannedPlayers(_server.target);
      }
      _fetchedAt = DateTime.now();
      _error = null;
    } on SignedOut {
      await _server.signOut();
    } on ApiError catch (e) {
      _error = e;
      if (e.isForbidden || e.isNotFoundOrHidden) {
        unawaited(_server.stillCan(ServerActions.playersRoster));
      }
    } on PanelException catch (e) {
      _error = e;
    } finally {
      _loaded = true;
      _fetching = false;
      _notify();
      if (_refreshAgain && !_disposed) {
        _refreshAgain = false;
        unawaited(refresh());
      }
    }
  }

  /// Runs [action] on [player]; the outcome is also returned for a toast.
  Future<ModerationOutcome> moderate(
    ModerationAction action,
    OnlinePlayer player, {
    String? reason,
  }) async {
    _busy = player.name;
    _notify();
    try {
      final target = _server.target;
      final entry = player.entry;
      switch (action) {
        case ModerationAction.kick:
          await _client.kickPlayer(
            target,
            playerName: player.name,
            target: entry?.targets[ServerActions.playersKick],
          );
        case ModerationAction.ban:
          await _client.banPlayer(
            target,
            playerName: player.name,
            target: entry?.targets[ServerActions.playersBan],
            reason: reason,
          );
        case ModerationAction.unban:
          await _client.unbanPlayer(
            target,
            playerName: player.name,
            target: entry?.targets[ServerActions.playersUnban],
          );
      }
      unawaited(refresh());
      return ModerationOutcome(action: action, player: player.name);
    } on SignedOut catch (e) {
      await _server.signOut();
      return ModerationOutcome(action: action, player: player.name, error: e);
    } on PanelException catch (e) {
      if (e is ApiError && (e.isForbidden || e.isNotFoundOrHidden)) {
        unawaited(_server.stillCan(ServerActions.playersRoster));
      }
      return ModerationOutcome(action: action, player: player.name, error: e);
    } finally {
      _busy = null;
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
    _server.removeListener(_serverChanged);
    super.dispose();
  }
}
