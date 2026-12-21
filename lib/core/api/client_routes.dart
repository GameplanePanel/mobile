part of 'client.dart';

/// The typed routes of the panel and the live streams of a server.
mixin _PanelRoutes on _PanelTransport {
  // Reads.

  /// `GET /fleet/servers`: every server the user may read, across clusters.
  Future<FleetServers> fleetServers({
    String? cluster,
    String? namespace,
    int? limit,
  }) async => _parse(
    await getJson(
      '/fleet/servers',
      query: <String, String>{
        'cluster': ?cluster,
        'namespace': ?namespace,
        if (limit != null) 'limit': '$limit',
      },
    ),
    FleetServers.fromJson,
  );

  /// `GET /servers/{name}`.
  Future<GameServer> server(ServerTarget target) async =>
      _parse((await onServer(target, 'GET', '')).raw, GameServer.fromJson);

  /// `GET /servers/{name}/access`: the actions the user may perform on the
  /// server. `availableActions` decides every button.
  Future<ServerAccess> serverAccess(ServerTarget target) async => _parse(
    (await onServer(target, 'GET', '/access')).raw,
    ServerAccess.fromJson,
  );

  /// Like [serverAccess], but null on `404`: a panel older than spec 039
  /// (before v0.7.0-beta.1) has no access route. The caller then shows the
  /// server read-only, with no action allowed. (A `404` also answers a hidden
  /// server; the caller reads the server itself first.)
  Future<ServerAccess?> serverAccessOrNull(ServerTarget target) async {
    try {
      return await serverAccess(target);
    } on ApiError catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  /// `GET /servers/{name}/players`.
  Future<PlayerList> players(ServerTarget target) async => _parse(
    (await onServer(target, 'GET', '/players')).raw,
    PlayerList.fromJson,
  );

  /// `GET /servers/{name}/template`: the console mode of the server's
  /// game. A panel that refuses or cannot answer gives [ConsoleMode.rcon],
  /// the dashboard's default.
  Future<ConsoleMode> consoleMode(ServerTarget target) async {
    try {
      return _parse<ConsoleMode>(
        (await onServer(target, 'GET', '/template')).raw,
        ConsoleMode.fromTemplate,
      );
    } on ApiError {
      return ConsoleMode.rcon;
    }
  }

  /// `GET /servers/{name}/events`: Kubernetes events about the server,
  /// newest first (at most 50).
  Future<List<ServerEvent>> serverEvents(ServerTarget target) async =>
      _parseRootList(
        (await onServer(target, 'GET', '/events')).raw,
        ServerEvent.fromJson,
      );

  /// `GET /servers/{name}/players/banned`.
  Future<List<BannedPlayer>> bannedPlayers(ServerTarget target) async =>
      _parseRootList(
        (await onServer(target, 'GET', '/players/banned')).raw,
        BannedPlayer.fromJson,
      );

  /// `GET /servers/{name}/logs/history` (the game log) or
  /// `/logs/pod/history` (the pod log, [pod] true): one page of older
  /// lines. [before] is the cursor of the previous page; a `409` ApiError
  /// means the log changed under the cursor.
  Future<LogHistoryPage> logHistory(
    ServerTarget target, {
    required bool pod,
    String? before,
  }) async => _parse(
    (await onServer(
      target,
      'GET',
      '/logs/${pod ? 'pod/' : ''}history',
      query: <String, String>{'before': ?before},
    )).raw,
    LogHistoryPage.fromJson,
  );

  /// Opens the live WebSocket `/ws/servers/{name}/{channel}` of a server
  /// (`console`, `console-pty`, `logs`, `logs/pod`). The panel authorises it
  /// with the session cookie like any request; `wss` only, no redirect.
  /// Failures map like a request: `401` is [SignedOut], `403` and `404`
  /// are [ApiError].
  Future<PanelSocket> openStream(
    ServerTarget target,
    String channel, {
    Map<String, String> query = const <String, String>{},
  }) async {
    try {
      final session = await _requireSession();
      final uri = _uri('/ws${_serverPath(target)}/$channel', <String, String>{
        ...target.query,
        ...query,
      }).replace(scheme: 'wss');
      return await _openSocket(uri, <String, String>{
        ..._sessionHeaders(session, csrf: false),
        ..._serverHeaders(target),
      }, timeout);
    } on SocketRefused catch (e) {
      if (e.status == 401) {
        await onSignedOut?.call();
        throw const SignedOut();
      }
      _throwForStatus(
        http.Response.bytes(
          e.body,
          e.status,
          headers: <String, String>{'content-type': e.contentType},
        ),
      );
      throw PanelNotAnswering(status: e.status);
    } on PanelException {
      rethrow;
    } on Exception catch (e) {
      throw _mapTransportError(e, _trust?.lastRefused);
    } on Error {
      // A broken handshake (for example a StateError from a duplicated
      // header) is a panel that does not answer properly.
      throw const PanelNotAnswering(status: 502);
    }
  }

  /// `POST /servers/{name}:wake`.
  Future<void> wakeServer(ServerTarget target) async {
    await onServer(target, 'POST', ':wake');
  }

  /// `POST /servers/{name}/players/unban`. [target] is the opaque moderation
  /// target of the banned entry, `targets['players.unban']`; when set it is
  /// sent instead of [playerName].
  Future<void> unbanPlayer(
    ServerTarget server, {
    required String playerName,
    String? target,
  }) async {
    await onServer(
      server,
      'POST',
      '/players/unban',
      body: <String, Object?>{
        if (target != null) 'target': target else 'name': playerName,
      },
    );
  }

  /// `GET /users/me`.
  Future<PanelUser> me() async =>
      _parse(await getJson('/users/me'), PanelUser.fromJson);

  /// `GET /users/me/preferences`: the accent colours only.
  Future<AccentPreferences> accentPreferences() async => _parse(
    await getJson('/users/me/preferences'),
    AccentPreferences.fromJson,
  );

  // Actions.

  /// `POST /servers/{name}:start`.
  Future<void> startServer(ServerTarget target) async {
    await onServer(target, 'POST', ':start');
  }

  /// `POST /servers/{name}:stop`.
  Future<void> stopServer(ServerTarget target) async {
    await onServer(target, 'POST', ':stop');
  }

  /// `POST /servers/{name}:restart`. A repeat with the same
  /// [idempotencyKey] from this device within 60 seconds does not restart
  /// the server again, so a retry after a lost answer is safe.
  Future<void> restartServer(
    ServerTarget target, {
    required String idempotencyKey,
  }) async {
    await _json(
      'POST',
      '${_serverPath(target)}:restart',
      query: target.query,
      extraHeaders: _serverHeaders(target, <String, String>{
        'Idempotency-Key': idempotencyKey,
      }),
    );
  }

  /// `POST /servers/{name}/players/kick`. [target] is the opaque moderation
  /// target of the roster entry, `entry.targets['players.kick']`; when set
  /// it is sent instead of [playerName].
  Future<void> kickPlayer(
    ServerTarget server, {
    required String playerName,
    String? target,
    String? reason,
  }) async {
    await onServer(
      server,
      'POST',
      '/players/kick',
      body: <String, Object?>{
        if (target != null) 'target': target else 'name': playerName,
        'reason': ?reason,
      },
    );
  }

  /// `POST /servers/{name}/players/ban`. [target] is the opaque moderation
  /// target of the roster entry, `entry.targets['players.ban']`; when set
  /// it is sent instead of [playerName].
  Future<void> banPlayer(
    ServerTarget server, {
    required String playerName,
    String? target,
    String? reason,
  }) async {
    await onServer(
      server,
      'POST',
      '/players/ban',
      body: <String, Object?>{
        if (target != null) 'target': target else 'name': playerName,
        'reason': ?reason,
      },
    );
  }

  /// `POST /backups`: starts a manual backup of the target server into
  /// [destination], the `spec.repoRef.name` of an earlier backup of that
  /// server (see [Backup.repoName]). The panel names it
  /// `<server>-manual-<suffix>`.
  Future<Backup> createBackup(
    ServerTarget target, {
    required String destination,
  }) async => _parse(
    await _json(
      'POST',
      '/backups',
      query: target.query,
      body: <String, Object?>{
        'apiVersion': 'gameplane.local/v1alpha1',
        'kind': 'Backup',
        'metadata': <String, Object?>{'generateName': '${target.name}-manual-'},
        'spec': <String, Object?>{
          'serverRef': <String, Object?>{'name': target.name},
          'repoRef': <String, Object?>{'name': destination, 'key': 'repo'},
        },
      },
    ),
    Backup.fromJson,
  );
}
