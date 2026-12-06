import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../storage/panel_connection.dart';
import '../storage/panel_store.dart';
import '../storage/token_store.dart';
import 'edge_trust.dart';
import 'errors.dart';
import 'json_view.dart';
import 'models/models.dart';
import 'panel_socket.dart';

export 'edge_trust.dart' show CertificateDetails, PinnedCertificate, edgeBuild;
export 'json_view.dart';
export 'models/models.dart';
export 'panel_socket.dart' show PanelSocket;

/// Reads the stored session of one panel, or null when none is stored.
typedef SessionReader = Future<PanelSession?> Function();

/// Answer of [PanelClient.signIn].
class SignInResult {
  const SignInResult({required this.session, required this.user});

  final PanelSession session;
  final PanelUser user;
}

final RegExp _sessionCookiePattern = RegExp(
  r'(?:^|[\s,;])gameplane_session=([^;,\s]+)',
);

/// The `gameplane_session` value in a (possibly comma-joined) `Set-Cookie`
/// header, or null.
String? _sessionCookie(String? header) {
  if (header == null) return null;
  final value = _sessionCookiePattern.firstMatch(header)?.group(1);
  return value == null || value.isEmpty ? null : value;
}

/// Time limit of every request, body included.
const Duration panelRequestTimeout = Duration(seconds: 20);

/// A sign-in method listed by `GET /auth/providers`.
class AuthProvider {
  const AuthProvider({
    required this.name,
    required this.kind,
    required this.label,
  });

  final String name;
  final String kind;
  final String label;
}

/// Result of [probePanel].
class PanelProbe {
  const PanelProbe({required this.isGameplane, this.providers = const []});

  /// True when the address answered with the `/auth/providers` shape.
  final bool isGameplane;

  /// Enabled sign-in methods; empty unless [isGameplane].
  final List<AuthProvider> providers;
}

/// Turns a user-typed address into a base URI: `https://` is assumed when no
/// scheme is given, and a trailing slash is dropped. Throws
/// [FormatException] for an address that is not an https URL: the session never
/// travels in cleartext.
Uri parsePanelAddress(String address) {
  var text = address.trim();
  if (!text.contains('://')) text = 'https://$text';
  final uri = Uri.parse(text);
  if (uri.scheme != 'https' || uri.host.isEmpty) {
    throw FormatException('not a panel address', address);
  }
  var path = uri.path;
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: path,
  );
}

/// Calls `GET /auth/providers` without a session and tells a Gameplane panel
/// from anything else by the response shape: a `200` JSON object with a
/// `providers` list of `{name, kind, label}` objects. Any other answer
/// gives `isGameplane == false`. Transport failures throw
/// [CannotReachPanel] or [CertificateNotTrusted]. [trustedCertificate] is
/// used by the edge build only (see [PanelClient.trustedCertificate]).
Future<PanelProbe> probePanel(
  String address, {
  http.Client? httpClient,
  Duration timeout = panelRequestTimeout,
  PinnedCertificate? trustedCertificate,
}) async {
  final client = PanelClient(
    baseUrl: parsePanelAddress(address),
    httpClient: httpClient,
    timeout: timeout,
    trustedCertificate: trustedCertificate,
  );
  try {
    final response = await client._send('GET', '/auth/providers');
    return _parseProbe(response);
  } finally {
    if (httpClient == null) client.close();
  }
}

PanelProbe _parseProbe(http.Response response) {
  const notGameplane = PanelProbe(isGameplane: false);
  if (response.statusCode != 200) return notGameplane;
  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(response.bodyBytes));
  } on FormatException {
    return notGameplane;
  }
  if (decoded is! Map<Object?, Object?>) return notGameplane;
  final list = decoded['providers'];
  if (list is! List<Object?>) return notGameplane;
  final providers = <AuthProvider>[];
  for (final entry in list) {
    if (entry is! Map<Object?, Object?>) return notGameplane;
    final name = entry['name'];
    final kind = entry['kind'];
    final label = entry['label'];
    if (name is! String || kind is! String || label is! String) {
      return notGameplane;
    }
    providers.add(AuthProvider(name: name, kind: kind, label: label));
  }
  return PanelProbe(isGameplane: true, providers: providers);
}

/// Most requests of one `access/preview` call.
const int _previewBatchSize = 256;

/// One exact check for `PanelClient.previewActions`.
class ActionRequest {
  const ActionRequest({
    required this.action,
    required this.transport,
    required this.operationName,
  });

  /// Action id, see `ServerActions`.
  final String action;

  /// `HTTP` or `WebSocket`.
  final String transport;

  /// Name of the operation the action guards.
  final String operationName;

  Map<String, Object?> toJson() => <String, Object?>{
    'action': action,
    'operation': <String, Object?>{
      'transport': transport,
      'name': operationName,
    },
  };
}

/// A download the user stopped (its `cancel` completed). Not a panel
/// failure: callers end quietly.
class DownloadCancelled implements Exception {
  const DownloadCancelled();
}

/// HTTP client of one panel. Authenticated requests carry
/// `Cookie: gameplane_session=<token>`, plus `X-Gameplane-CSRF` on every
/// mutation; TLS uses the platform trust store only (no certificate
/// callback is installed), except in the edge build, whose client for this
/// panel also has [trustedCertificate] as a trust anchor (chain and host
/// name are still verified, see [PanelTrust]); bodies are JSON;
/// every request ends within [timeout]. Failures are thrown as
/// [PanelException]s.
class PanelClient {
  PanelClient({
    required Uri baseUrl,
    SessionReader? readSession,
    http.Client? httpClient,
    Duration timeout = panelRequestTimeout,
    Future<void> Function()? onSignedOut,
    SocketOpener? socketOpener,
    PinnedCertificate? trustedCertificate,
  }) : this._(
         baseUrl: baseUrl,
         readSession: readSession,
         httpClient: httpClient,
         timeout: timeout,
         onSignedOut: onSignedOut,
         socketOpener: socketOpener,
         trust: edgeBuild
             ? PanelTrust(baseUrl, pinned: trustedCertificate)
             : null,
       );

  PanelClient._({
    required this.baseUrl,
    required this.readSession,
    required http.Client? httpClient,
    required this.timeout,
    required this.onSignedOut,
    required SocketOpener? socketOpener,
    required PanelTrust? trust,
  }) : _trust = trust,
       _http =
           httpClient ??
           (trust == null ? http.Client() : IOClient(trust.httpClient())),
       _openSocket =
           socketOpener ??
           (trust == null
               ? openWebSocket
               : (url, headers, timeout) =>
                     openWebSocket(url, headers, timeout, trust: trust));

  /// Client for a stored panel; the session is read from the secure store on
  /// each request, so a sign-out elsewhere takes effect at once.
  factory PanelClient.forPanel(
    PanelStore store,
    PanelConnection connection, {
    http.Client? httpClient,
    Duration timeout = panelRequestTimeout,
    SocketOpener? socketOpener,
  }) => PanelClient(
    socketOpener: socketOpener,
    baseUrl: parsePanelAddress(connection.address),
    readSession: () => store.session(connection.panelId),
    onSignedOut: () => store.signOut(connection.panelId),
    httpClient: httpClient,
    timeout: timeout,
    trustedCertificate: connection.trustedCertificate,
  );

  final Uri baseUrl;
  final SessionReader? readSession;

  /// Called once when the panel answers `401` to a request that carried the
  /// session, before [SignedOut] is thrown; it wipes the session of this
  /// panel. [signOut] calls it too.
  final Future<void> Function()? onSignedOut;
  final Duration timeout;
  final http.Client _http;
  final SocketOpener _openSocket;

  /// Edge build only: the certificate pinned for this panel and the last
  /// one refused. Null in release builds.
  final PanelTrust? _trust;

  /// The certificate the user chose to trust for this panel (edge build
  /// only; always null in release builds).
  PinnedCertificate? get trustedCertificate => _trust?.pinned;

  void close() => _http.close();

  // Sign-in with the panel's password session.

  /// `POST /auth/login` (no cookie sent). A refusal arrives as [ApiError] (a
  /// `401` is not [SignedOut] here: no session was sent); show only the
  /// generic "invalid credentials" text for it. A `403` means the panel's
  /// local sign-in is disabled.
  Future<SignInResult> signIn({
    required String username,
    required String password,
  }) async {
    final response = await _send(
      'POST',
      '/auth/login',
      body: <String, Object?>{'username': username, 'password': password},
    );
    _throwForStatus(response);
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw PanelNotAnswering(status: response.statusCode);
    }
    final token = _sessionCookie(response.headers['set-cookie']);
    if (token == null) throw PanelNotAnswering(status: response.statusCode);
    return _parse(decoded, (json) {
      final csrf = json.string('csrf');
      return SignInResult(
        session: PanelSession(
          sessionToken: token,
          csrf: csrf,
          signedInAt: DateTime.now().toUtc(),
        ),
        user: PanelUser.fromJson(json.object('user')),
      );
    });
  }

  /// `POST /auth/logout`, best effort (any failure is ignored), then
  /// [onSignedOut] wipes the stored session of this panel.
  Future<void> signOut() async {
    try {
      await _send('POST', '/auth/logout', authenticated: true);
    } on PanelException {
      // Best effort: the session is wiped locally either way.
    }
    await onSignedOut?.call();
  }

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
  Future<GameServer> server(ServerTarget target) async => _parse(
    await _json(
      'GET',
      _serverPath(target),
      query: target.query,
      extraHeaders: _serverHeaders(target),
    ),
    GameServer.fromJson,
  );

  /// `GET /servers/{name}/access`: the actions the user may perform on the
  /// server. `availableActions` decides every button.
  Future<ServerAccess> serverAccess(ServerTarget target) async => _parse(
    await _json(
      'GET',
      '${_serverPath(target)}/access',
      query: target.query,
      extraHeaders: _serverHeaders(target),
    ),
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

  /// `POST /servers/{name}/access/preview`: exact checks of [requests] (by
  /// key) in batches of at most 256. A key is true only when the panel
  /// answered `permitted`.
  Future<Map<String, bool>> previewActions(
    ServerTarget target,
    Map<String, ActionRequest> requests,
  ) async {
    final keys = requests.keys.toList();
    final result = <String, bool>{};
    for (var i = 0; i < keys.length; i += _previewBatchSize) {
      final batch = keys.sublist(
        i,
        i + _previewBatchSize > keys.length
            ? keys.length
            : i + _previewBatchSize,
      );
      final decoded = await _json(
        'POST',
        '${_serverPath(target)}/access/preview',
        query: <String, String>{
          'namespace': target.namespace,
          if (target.cluster != 'local') 'cluster': target.cluster,
        },
        body: <String, Object?>{
          if (target.uid.isNotEmpty) 'expectedUid': target.uid,
          'requests': [for (final k in batch) requests[k]!.toJson()],
        },
        extraHeaders: _serverHeaders(target),
      );
      if (decoded is! List<Object?> || decoded.length != batch.length) {
        throw const PanelNotAnswering(status: 200);
      }
      for (var j = 0; j < batch.length; j++) {
        final item = decoded[j];
        result[batch[j]] =
            item is Map<Object?, Object?> && item['status'] == 'permitted';
      }
    }
    return result;
  }

  /// `GET /servers/{name}/capabilities`.
  Future<ServerCapabilities> serverCapabilities(ServerTarget target) async =>
      _parse(
        await _json(
          'GET',
          '${_serverPath(target)}/capabilities',
          query: target.query,
          extraHeaders: _serverHeaders(target),
        ),
        ServerCapabilities.fromJson,
      );

  /// `GET /backups`: the backups of the target's namespace.
  Future<List<Backup>> backups(ServerTarget target) async => _parseList(
    await getJson('/backups', query: target.query),
    Backup.listFromJson,
  );

  /// `GET /servers/{name}/players`.
  Future<PlayerList> players(ServerTarget target) async => _parse(
    await _json(
      'GET',
      '${_serverPath(target)}/players',
      query: target.query,
      extraHeaders: _serverHeaders(target),
    ),
    PlayerList.fromJson,
  );

  /// `GET /servers/{name}/template`: the console mode of the server's
  /// game. A panel that refuses or cannot answer gives [ConsoleMode.rcon],
  /// the dashboard's default.
  Future<ConsoleMode> consoleMode(ServerTarget target) async {
    try {
      return _parse<ConsoleMode>(
        await _json(
          'GET',
          '${_serverPath(target)}/template',
          query: target.query,
          extraHeaders: _serverHeaders(target),
        ),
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
        await _json(
          'GET',
          '${_serverPath(target)}/events',
          query: target.query,
          extraHeaders: _serverHeaders(target),
        ),
        ServerEvent.fromJson,
      );

  /// `GET /servers/{name}/players/banned`.
  Future<List<BannedPlayer>> bannedPlayers(ServerTarget target) async =>
      _parseRootList(
        await _json(
          'GET',
          '${_serverPath(target)}/players/banned',
          query: target.query,
          extraHeaders: _serverHeaders(target),
        ),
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
    await _json(
      'GET',
      '${_serverPath(target)}/logs/${pod ? 'pod/' : ''}history',
      query: <String, String>{...target.query, 'before': ?before},
      extraHeaders: _serverHeaders(target),
    ),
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
      final session = await readSession?.call();
      if (session == null || session.sessionToken.isEmpty) {
        throw const SignedOut();
      }
      final uri = _uri('/ws${_serverPath(target)}/$channel', <String, String>{
        ...target.query,
        ...query,
      }).replace(scheme: 'wss');
      return await _openSocket(uri, <String, String>{
        'Cookie': 'gameplane_session=${session.sessionToken}',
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
    await _json(
      'POST',
      '${_serverPath(target)}:wake',
      query: target.query,
      extraHeaders: _serverHeaders(target),
    );
  }

  /// `POST /servers/{name}/players/unban`. [target] is the opaque moderation
  /// target of the banned entry, `targets['players.unban']`; when set it is
  /// sent instead of [playerName].
  Future<void> unbanPlayer(
    ServerTarget server, {
    required String playerName,
    String? target,
  }) async {
    await _json(
      'POST',
      '${_serverPath(server)}/players/unban',
      query: server.query,
      body: <String, Object?>{
        if (target != null) 'target': target else 'name': playerName,
      },
      extraHeaders: _serverHeaders(server),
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
    await _json(
      'POST',
      '${_serverPath(target)}:start',
      query: target.query,
      extraHeaders: _serverHeaders(target),
    );
  }

  /// `POST /servers/{name}:stop`.
  Future<void> stopServer(ServerTarget target) async {
    await _json(
      'POST',
      '${_serverPath(target)}:stop',
      query: target.query,
      extraHeaders: _serverHeaders(target),
    );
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
    await _json(
      'POST',
      '${_serverPath(server)}/players/kick',
      query: server.query,
      body: <String, Object?>{
        if (target != null) 'target': target else 'name': playerName,
        'reason': ?reason,
      },
      extraHeaders: _serverHeaders(server),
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
    await _json(
      'POST',
      '${_serverPath(server)}/players/ban',
      query: server.query,
      body: <String, Object?>{
        if (target != null) 'target': target else 'name': playerName,
        'reason': ?reason,
      },
      extraHeaders: _serverHeaders(server),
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

  // Generic calls of the screens added with the round-3 design: they read
  // the answer with the lenient [J] reader.

  /// [method] on [path] with [query] and a JSON [body]. Failures throw like
  /// every other call ([SignedOut] after a `401`, [ApiError], …).
  Future<J> call(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    Map<String, String>? headers,
  }) async => J(
    await _json(method, path, body: body, query: query, extraHeaders: headers),
  );

  /// [method] on a route of [target] (`/servers/{name}` + [suffix], for
  /// example `/files/list` or `:clone`), with the server's query and uid
  /// header.
  Future<J> onServer(
    ServerTarget target,
    String method,
    String suffix, {
    Map<String, String>? query,
    Object? body,
  }) => call(
    method,
    serverPath(target, suffix),
    query: serverQuery(target, query),
    body: body,
    headers: _serverHeaders(target),
  );

  /// The path of [target]'s route [suffix].
  String serverPath(ServerTarget target, [String suffix = '']) =>
      '${_serverPath(target)}$suffix';

  /// The query that selects [target], plus [extra].
  Map<String, String> serverQuery(
    ServerTarget target, [
    Map<String, String>? extra,
  ]) => <String, String>{...target.query, ...?extra};

  /// The headers of a per-server request.
  Map<String, String> serverHeaders(ServerTarget target) =>
      _serverHeaders(target);

  /// A GET whose answer is not JSON (a text file), as text.
  Future<String> text(
    String path, {
    Map<String, String>? query,
    Map<String, String>? headers,
  }) async {
    final response = await _send(
      'GET',
      path,
      query: query,
      extraHeaders: headers,
      authenticated: true,
    );
    await _checkAuthenticated(response);
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  /// Sends [body] as is (an octet stream, a text file) and reads a JSON
  /// answer, if any. [onProgress] gets the bytes sent so far; completing
  /// [cancel] aborts the request. No time limit applies, so a large upload
  /// can take as long as it needs.
  Future<J> sendStream(
    String method,
    String path, {
    required Stream<List<int>> body,
    required int length,
    Map<String, String>? query,
    Map<String, String>? headers,
    String contentType = 'application/octet-stream',
    void Function(int sent)? onProgress,
    Future<void>? cancel,
  }) async {
    final session = await readSession?.call();
    if (session == null || session.sessionToken.isEmpty) {
      throw const SignedOut();
    }
    final request =
        http.AbortableStreamedRequest(
            method,
            _uri(path, query),
            abortTrigger: cancel,
          )
          ..followRedirects = false
          ..contentLength = length
          ..headers['Accept'] = 'application/problem+json, application/json'
          ..headers['Content-Type'] = contentType
          ..headers['Cookie'] = 'gameplane_session=${session.sessionToken}'
          ..headers['X-Gameplane-CSRF'] = session.csrf;
    if (headers != null) request.headers.addAll(headers);
    _trust?.beginAttempt();
    final http.Response response;
    try {
      final sending = _http.send(request);
      var sent = 0;
      await request.sink.addStream(
        body.map((chunk) {
          sent += chunk.length;
          onProgress?.call(sent);
          return chunk;
        }),
      );
      await request.sink.close();
      response = await http.Response.fromStream(await sending);
    } on PanelException {
      rethrow;
    } on Exception catch (e) {
      throw _mapTransportError(e, _trust?.lastRefused);
    }
    await _checkAuthenticated(response);
    if (response.bodyBytes.isEmpty) return J.none;
    try {
      return J(jsonDecode(utf8.decode(response.bodyBytes)));
    } on FormatException {
      return J.none;
    }
  }

  /// Sends one file as `multipart/form-data` (field [field]) without
  /// holding it in memory: the parts around the file are written before
  /// and after [body]. Used by the routes that take a form upload (a mod
  /// file, a module bundle).
  Future<J> sendMultipart(
    String path, {
    required String filename,
    required Stream<List<int>> body,
    required int length,
    String field = 'file',
    Map<String, String> fields = const {},
    Map<String, String>? query,
    Map<String, String>? headers,
    void Function(int sent)? onProgress,
    Future<void>? cancel,
  }) {
    final boundary =
        'gameplane-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
    final safeName = filename
        .replaceAll('"', '_')
        .replaceAll('\r', '_')
        .replaceAll('\n', '_');
    final head = StringBuffer();
    fields.forEach((k, v) {
      head
        ..write('--$boundary\r\n')
        ..write('Content-Disposition: form-data; name="$k"\r\n\r\n')
        ..write('$v\r\n');
    });
    head
      ..write('--$boundary\r\n')
      ..write(
        'Content-Disposition: form-data; name="$field"; '
        'filename="$safeName"\r\n',
      )
      ..write('Content-Type: application/octet-stream\r\n\r\n');
    final before = utf8.encode(head.toString());
    final after = utf8.encode('\r\n--$boundary--\r\n');
    Stream<List<int>> all() async* {
      yield before;
      yield* body;
      yield after;
    }

    return sendStream(
      'POST',
      path,
      body: all(),
      length: before.length + length + after.length,
      query: query,
      headers: headers,
      contentType: 'multipart/form-data; boundary=$boundary',
      onProgress: onProgress,
      cancel: cancel,
    );
  }

  /// Streams the answer of [method] on [path] into [out] (a backup archive,
  /// a file, a capture). [onProgress] gets the bytes written and the total
  /// when the panel says it; completing [cancel] aborts. A failure removes
  /// the partial file.
  Future<void> downloadTo(
    String path,
    File out, {
    String method = 'GET',
    Map<String, Object>? query,
    Map<String, String>? headers,
    Object? body,
    void Function(int done, int? total)? onProgress,
    Future<void>? cancel,
  }) async {
    final session = await readSession?.call();
    if (session == null || session.sessionToken.isEmpty) {
      throw const SignedOut();
    }
    final request =
        http.AbortableRequest(method, _uri(path, query), abortTrigger: cancel)
          ..followRedirects = false
          ..headers['Accept'] = '*/*'
          ..headers['Cookie'] = 'gameplane_session=${session.sessionToken}';
    if (method != 'GET') request.headers['X-Gameplane-CSRF'] = session.csrf;
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    if (headers != null) request.headers.addAll(headers);
    _trust?.beginAttempt();
    try {
      final streamed = await _http.send(request);
      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        await _checkAuthenticated(await http.Response.fromStream(streamed));
        return;
      }
      final sink = out.openWrite();
      var done = 0;
      try {
        await sink.addStream(
          streamed.stream.map((chunk) {
            done += chunk.length;
            onProgress?.call(done, streamed.contentLength);
            return chunk;
          }),
        );
      } finally {
        await sink.close();
      }
    } on PanelException {
      rethrow;
    } on http.RequestAbortedException {
      _removePartial(out);
      throw const DownloadCancelled();
    } on FileSystemException {
      // The phone could not write the file: not a network failure.
      _removePartial(out);
      rethrow;
    } on Exception catch (e) {
      _removePartial(out);
      throw _mapTransportError(e, _trust?.lastRefused);
    }
  }

  static void _removePartial(File out) {
    try {
      if (out.existsSync()) out.deleteSync();
    } on FileSystemException {
      // Nothing more to clean up.
    }
  }

  /// Throws for a failed answer to an authenticated request; a `401` ends
  /// the session first.
  Future<void> _checkAuthenticated(http.Response response) async {
    if (response.statusCode == 401) {
      await onSignedOut?.call();
      throw const SignedOut();
    }
    _throwForStatus(response);
  }

  String _serverPath(ServerTarget target) =>
      '/servers/${Uri.encodeComponent(target.name)}';

  /// Headers of a per-server request: `X-Gameplane-Server-UID` when the uid
  /// is known, plus [extra].
  Map<String, String> _serverHeaders(
    ServerTarget target, [
    Map<String, String> extra = const <String, String>{},
  ]) => <String, String>{
    if (target.uid.isNotEmpty) 'X-Gameplane-Server-UID': target.uid,
    ...extra,
  };

  // Generic calls for the other panel routes.

  Future<Object?> getJson(
    String path, {
    Map<String, String>? query,
    bool authenticated = true,
  }) => _json('GET', path, query: query, authenticated: authenticated);

  Future<Object?> postJson(
    String path, [
    Object? body,
    Map<String, String>? headers,
  ]) => _json('POST', path, body: body, extraHeaders: headers);

  Future<Object?> putJson(String path, Object? body) =>
      _json('PUT', path, body: body);

  Future<Object?> delete(String path) => _json('DELETE', path);

  Future<Object?> _json(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    Map<String, String>? extraHeaders,
    bool authenticated = true,
  }) async {
    final response = await _send(
      method,
      path,
      body: body,
      query: query,
      extraHeaders: extraHeaders,
      authenticated: authenticated,
    );
    if (response.statusCode == 401 && authenticated) {
      await onSignedOut?.call();
      throw const SignedOut();
    }
    _throwForStatus(response);
    if (response.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      // A success that is not JSON did not come from the panel's API.
      throw PanelNotAnswering(status: response.statusCode);
    }
  }

  /// The address of [path]; a [query] value is a `String` or, for a key
  /// that repeats (`path=a&path=b`), an `Iterable<String>`.
  Uri _uri(String path, Map<String, Object>? query) {
    final base = baseUrl.path.endsWith('/')
        ? baseUrl.path.substring(0, baseUrl.path.length - 1)
        : baseUrl.path;
    return baseUrl.replace(
      path: '$base$path',
      queryParameters: query == null || query.isEmpty ? null : query,
    );
  }

  Future<http.Response> _send(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    Map<String, String>? extraHeaders,
    bool authenticated = false,
  }) async {
    PanelSession? session;
    if (authenticated) {
      session = await readSession?.call();
      if (session == null || session.sessionToken.isEmpty) {
        throw const SignedOut();
      }
    }
    final request =
        http.AbortableRequest(
            method,
            _uri(path, query),
            abortTrigger: Future<void>.delayed(timeout),
          )
          // A redirect would resend the cookie to another place; none is followed.
          ..followRedirects = false
          ..headers['Accept'] = 'application/problem+json, application/json';
    if (session != null) {
      request.headers['Cookie'] = 'gameplane_session=${session.sessionToken}';
      if (method != 'GET' && method != 'HEAD') {
        request.headers['X-Gameplane-CSRF'] = session.csrf;
      }
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    if (extraHeaders != null) {
      for (final k in extraHeaders.keys) {
        final l = k.toLowerCase();
        if (l == 'cookie' ||
            l == 'authorization' ||
            l == 'host' ||
            l == 'x-gameplane-csrf') {
          throw ArgumentError.value(k, 'extraHeaders', 'not allowed');
        }
      }
      request.headers.addAll(extraHeaders);
    }
    // Edge build: a certificate refused by an earlier request is not shown.
    _trust?.beginAttempt();
    try {
      final streamed = await _http.send(request);
      return await http.Response.fromStream(streamed);
    } on PanelException {
      rethrow;
    } on Exception catch (e) {
      throw _mapTransportError(e, _trust?.lastRefused);
    }
  }
}

/// [refused] is the certificate an edge-build client refused (null in
/// release builds); it travels with [CertificateNotTrusted].
PanelException _mapTransportError(Object error, [CertificateDetails? refused]) {
  if (error is CertificateException) {
    return CertificateNotTrusted(certificate: refused);
  }
  if (error is HandshakeException &&
      '${error.osError?.message} ${error.message}'.contains(
        'CERTIFICATE_VERIFY_FAILED',
      )) {
    return CertificateNotTrusted(certificate: refused);
  }
  if (error is http.ClientException) {
    final text = error.message;
    if (text.contains('HandshakeException') ||
        text.contains('CERTIFICATE_VERIFY_FAILED') ||
        text.contains('CertificateException')) {
      return CertificateNotTrusted(certificate: refused);
    }
  }
  // Timeout, socket, DNS, refused, reset, malformed answer: unreachable.
  return const CannotReachPanel();
}

void _throwForStatus(http.Response response) {
  final status = response.statusCode;
  if (status >= 200 && status < 300) return;
  final problem = _parseProblem(response);
  if (problem != null) throw problem;
  final type = response.headers['content-type'] ?? '';
  if (type.contains('json')) {
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      decoded = null;
    }
    if (decoded is Map<Object?, Object?>) {
      final err = decoded['error'];
      throw ApiError(
        id: 'server.generic.$status',
        status: status,
        detail: err is String ? err : null,
      );
    }
  }
  if (status >= 500) {
    // The panel's own plain-text error (Go's http.Error), such as a 502
    // "player query unavailable" from a server's agent, is shown as is. A
    // proxy's error page is HTML: the panel itself is not answering.
    final detail = _plainTextError(response);
    if (detail != null) {
      throw ApiError(
        id: 'server.generic.$status',
        status: status,
        detail: detail,
      );
    }
    throw PanelNotAnswering(status: status);
  }
  if (status >= 300 && status < 400) {
    throw PanelNotAnswering(status: status);
  }
  throw ApiError(id: 'server.generic.$status', status: status);
}

/// The short one-line body of a `text/plain` error, or null.
String? _plainTextError(http.Response response) {
  final type = response.headers['content-type'] ?? '';
  if (!type.startsWith('text/plain')) return null;
  final String body;
  try {
    body = utf8.decode(response.bodyBytes).trim();
  } on FormatException {
    return null;
  }
  if (body.isEmpty || body.length > 200 || body.contains('\n')) return null;
  if (body.startsWith('<') || _proxyStatusText.hasMatch(body)) return null;
  return body;
}

/// A bare status line, as a reverse proxy (Traefik, Caddy, …) sends when
/// the panel behind it does not answer.
final RegExp _proxyStatusText = RegExp(
  r'^(\d{3}\s+)?(bad gateway|service unavailable|gateway time-?out|'
  r'internal server error)$',
  caseSensitive: false,
);

/// Reads a Gameplane error document: JSON with a `messageId` (`id` is
/// accepted as a spelling of it), the status, the `args` and the English
/// `detail`.
ApiError? _parseProblem(http.Response response) {
  final type = response.headers['content-type'] ?? '';
  if (!type.contains('json')) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(response.bodyBytes));
  } on FormatException {
    return null;
  }
  if (decoded is! Map<Object?, Object?>) return null;
  final id = decoded['messageId'] ?? decoded['id'];
  if (id is! String || id.isEmpty) return null;
  final args = decoded['args'];
  final detail = decoded['detail'];
  return ApiError(
    id: id,
    status: response.statusCode,
    args: args is Map<Object?, Object?>
        ? args.cast<String, Object?>()
        : const <String, Object?>{},
    detail: detail is String ? detail : null,
  );
}

/// Reads a success body with [read]. A body that does not have the expected
/// shape did not come from the panel's API, like a non-JSON one.
T _parse<T>(Object? body, T Function(JsonObject json) read) {
  try {
    return read(JsonObject.of(body));
  } on FormatException {
    throw const PanelNotAnswering(status: 200);
  }
}

List<T> _parseList<T>(Object? body, List<T> Function(Object? body) read) {
  try {
    return read(body);
  } on FormatException {
    throw const PanelNotAnswering(status: 200);
  }
}

/// Reads a success body that is a JSON array of objects (or null: Go writes
/// an empty slice as null).
List<T> _parseRootList<T>(Object? body, T Function(JsonObject json) read) {
  if (body == null) return const [];
  if (body is! List<Object?>) throw const PanelNotAnswering(status: 200);
  try {
    return List<T>.unmodifiable([
      for (var i = 0; i < body.length; i++)
        read(JsonObject.of(body[i], '[$i]')),
    ]);
  } on FormatException {
    throw const PanelNotAnswering(status: 200);
  }
}
