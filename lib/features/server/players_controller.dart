import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import 'server_controller.dart';

/// A moderation action on a player.
enum ModerationAction { kick, ban, unban }

/// The four lists of the Players tab.
enum PlayersView {
  online,
  banned,
  operators,
  whitelist;

  String get messageId => 'mobile.players.view_$name';
}

/// One player of the operators list or the whitelist.
class ListedPlayer {
  const ListedPlayer({
    required this.name,
    this.detail,
    this.targets = const {},
  });

  factory ListedPlayer.fromJson(J json) => ListedPlayer(
    name: json['displayName'].os ?? json['name'].s,
    detail: json['uuid'].os,
    targets: json['targets'].strMap,
  );

  final String name;
  final String? detail;

  /// Opaque moderation targets (`allowlist.remove`).
  final Map<String, String> targets;
}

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
/// (`players.count`), the ban list (`players.bans`), the operators
/// (`players.operators`), the whitelist (`allowlist.view`, `.add`,
/// `.remove`) and kick, ban and unban.
class PlayersController extends ChangeNotifier {
  PlayersController({required this._client, required this._server}) {
    _server.addListener(_serverChanged);
  }

  static const Duration pollInterval = Duration(seconds: 15);

  final PanelClient _client;
  final ServerController _server;

  PlayerList? _list;
  List<BannedPlayer>? _banned;
  List<ListedPlayer>? _operators;
  List<ListedPlayer>? _whitelist;
  PlayersView _view = PlayersView.online;
  DateTime? _fetchedAt;
  Object? _error;
  bool _loaded = false;
  bool _fetching = false;
  bool _refreshAgain = false;
  bool _active = false;
  bool _disposed = false;
  String? _busy;
  Timer? _timer;

  PlayerList? get list => _list;
  List<BannedPlayer>? get banned => _banned;
  List<ListedPlayer>? get operators => _operators;
  List<ListedPlayer>? get whitelist => _whitelist;
  DateTime? get fetchedAt => _fetchedAt;
  Object? get error => _error;

  /// True until the first answer.
  bool get loading => !_loaded;

  /// The lists the user may open, in the order of the switch.
  List<PlayersView> get views => [
    if (canRoster || canCount) PlayersView.online,
    if (canSeeBans) PlayersView.banned,
    if (canOperators) PlayersView.operators,
    if (canWhitelist) PlayersView.whitelist,
  ];

  /// The list on show.
  PlayersView get view {
    final all = views;
    if (all.contains(_view)) return _view;
    return all.isEmpty ? PlayersView.online : all.first;
  }

  bool get canOperators =>
      _server.can(ServerActions.playersOperators) &&
      (_list?.capabilities.operators ?? true);
  bool get canWhitelist =>
      _server.can(ServerActions.allowlistView) &&
      (_list?.capabilities.whitelist ?? true);
  bool get canWhitelistAdd => _server.can(ServerActions.allowlistAdd);
  bool get canWhitelistRemove => _server.can(ServerActions.allowlistRemove);

  /// The game has no player lists and no moderation at all.
  bool get notSupported {
    final list = _list;
    if (list == null) return false;
    final caps = list.capabilities;
    return !list.onlineKnown &&
        list.players.isEmpty &&
        !caps.kick &&
        !caps.ban &&
        !caps.unban &&
        !caps.whitelist &&
        !caps.operators;
  }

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

  void select(PlayersView view) {
    if (_view == view) return;
    _view = view;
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
      switch (view) {
        case PlayersView.banned:
          _banned = await _client.bannedPlayers(_server.target);
        case PlayersView.operators:
          final j = await _client.onServer(
            _server.target,
            'GET',
            '/players/operators',
          );
          _operators = [for (final e in j.list) ListedPlayer.fromJson(e)];
        case PlayersView.whitelist:
          final j = await _client.onServer(
            _server.target,
            'GET',
            '/players/whitelist',
            query: const {'projection': 'entries'},
          );
          _whitelist = [
            for (final e in j.list)
              e.isMap ? ListedPlayer.fromJson(e) : ListedPlayer(name: e.s),
          ];
        case PlayersView.online:
          break;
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

  /// Adds [name] to the whitelist (`allowlist.add`); throws the panel's
  /// refusal.
  Future<void> addToWhitelist(String name) async {
    _busy = name;
    _notify();
    try {
      await _client.onServer(
        _server.target,
        'POST',
        '/players/whitelist/add',
        body: <String, Object?>{'name': name},
      );
      unawaited(refresh());
    } on SignedOut {
      await _server.signOut();
      rethrow;
    } on ApiError catch (e) {
      if (e.isForbidden || e.isNotFoundOrHidden) {
        unawaited(_server.stillCan(ServerActions.playersRoster));
      }
      rethrow;
    } finally {
      _busy = null;
      _notify();
    }
  }

  /// Removes [player] from the whitelist (`allowlist.remove`).
  Future<void> removeFromWhitelist(ListedPlayer player) async {
    _busy = player.name;
    _notify();
    try {
      final target = player.targets[ServerActions.allowlistRemove];
      await _client.onServer(
        _server.target,
        'POST',
        '/players/whitelist/remove',
        body: <String, Object?>{
          if (target != null) 'target': target else 'name': player.name,
        },
      );
      unawaited(refresh());
    } on SignedOut {
      await _server.signOut();
      rethrow;
    } on ApiError catch (e) {
      if (e.isForbidden || e.isNotFoundOrHidden) {
        unawaited(_server.stillCan(ServerActions.playersRoster));
      }
      rethrow;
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
