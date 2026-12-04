import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../storage/panel_connection.dart';
import '../storage/panel_store.dart';
import 'errors.dart';
import 'models/models.dart';

export 'models/models.dart';

/// Reads the device token of one panel, or null when none is stored.
typedef TokenReader = Future<String?> Function();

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
/// [FormatException] for an address that is not an https URL: the token never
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

/// Calls `GET /auth/providers` without a token and tells a Gameplane panel
/// from anything else by the response shape: a `200` JSON object with a
/// `providers` list of `{name, kind, label}` objects. Any other answer
/// gives `isGameplane == false`. Transport failures throw
/// [CannotReachPanel] or [CertificateNotTrusted].
Future<PanelProbe> probePanel(
  String address, {
  http.Client? httpClient,
  Duration timeout = panelRequestTimeout,
}) async {
  final client = PanelClient(
    baseUrl: parsePanelAddress(address),
    httpClient: httpClient,
    timeout: timeout,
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

/// HTTP client of one panel. Requests carry `Authorization: Bearer <token>`
/// and never a cookie; TLS uses the platform trust store only (no
/// certificate callback is installed); bodies are JSON; every request ends
/// within [timeout]. Failures are thrown as [PanelException]s.
class PanelClient {
  PanelClient({
    required this.baseUrl,
    this.readToken,
    http.Client? httpClient,
    this.timeout = panelRequestTimeout,
    this.onSignedOut,
  }) : _http = httpClient ?? http.Client();

  /// Client for a stored panel; the token is read from the secure store on
  /// each request, so a sign-out elsewhere takes effect at once.
  factory PanelClient.forPanel(
    PanelStore store,
    PanelConnection connection, {
    http.Client? httpClient,
    Duration timeout = panelRequestTimeout,
  }) => PanelClient(
    baseUrl: parsePanelAddress(connection.address),
    readToken: () => store.token(connection.panelId),
    onSignedOut: () => store.signOut(connection.panelId),
    httpClient: httpClient,
    timeout: timeout,
  );

  final Uri baseUrl;
  final TokenReader? readToken;

  /// Called once when the panel answers `401` to a request that carried the
  /// token, before [SignedOut] is thrown; it wipes the token of this panel.
  final Future<void> Function()? onSignedOut;
  final Duration timeout;
  final http.Client _http;

  void close() => _http.close();

  // Device sign-in (contracts/rest-api.md).

  /// `POST /auth/device/login`. A refusal arrives as [ApiError] (a `401` is
  /// not [SignedOut] here: no token was sent).
  Future<DeviceSignIn> deviceLogin({
    required String username,
    required String password,
    required String deviceName,
    required String platform,
  }) async {
    final body = await _json(
      'POST',
      '/auth/device/login',
      body: <String, Object?>{
        'username': username,
        'password': password,
        'deviceName': deviceName,
        'platform': platform,
      },
      authenticated: false,
    );
    return _parse(body, DeviceSignIn.fromJson);
  }

  /// `POST /auth/device/exchange`: trades the single-use single-sign-on code
  /// and its PKCE verifier for a device token.
  Future<DeviceSignIn> deviceExchange({
    required String code,
    required String verifier,
  }) async {
    final body = await _json(
      'POST',
      '/auth/device/exchange',
      body: <String, Object?>{'code': code, 'verifier': verifier},
      authenticated: false,
    );
    return _parse(body, DeviceSignIn.fromJson);
  }

  /// `DELETE /auth/device`: revokes the calling device on the panel.
  Future<void> deviceSignOut() async {
    await delete('/auth/device');
  }

  /// `GET /mobile/v1/meta`.
  Future<PanelMeta> meta() async =>
      _parse(await getJson('/mobile/v1/meta'), PanelMeta.fromJson);

  // Reads on the device allow-list.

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

  /// `GET /users/me`.
  Future<PanelUser> me() async =>
      _parse(await getJson('/users/me'), PanelUser.fromJson);

  /// `GET /users/me/preferences`: the accent colours only.
  Future<AccentPreferences> accentPreferences() async => _parse(
    await getJson('/users/me/preferences'),
    AccentPreferences.fromJson,
  );

  /// `GET /users/me/devices`.
  Future<List<DeviceInfo>> devices() async =>
      _parseList(await getJson('/users/me/devices'), DeviceInfo.listFromJson);

  // Actions on the device allow-list.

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

  Uri _uri(String path, Map<String, String>? query) {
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
    String? token;
    if (authenticated) {
      token = await readToken?.call();
      if (token == null || token.isEmpty) throw const SignedOut();
    }
    final request =
        http.AbortableRequest(
            method,
            _uri(path, query),
            abortTrigger: Future<void>.delayed(timeout),
          )
          // A redirect would resend the token to another place; none is followed.
          ..followRedirects = false
          ..headers['Accept'] = 'application/problem+json, application/json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    if (extraHeaders != null) {
      for (final k in extraHeaders.keys) {
        final l = k.toLowerCase();
        if (l == 'cookie' || l == 'authorization' || l == 'host') {
          throw ArgumentError.value(k, 'extraHeaders', 'not allowed');
        }
      }
      request.headers.addAll(extraHeaders);
    }
    try {
      final streamed = await _http.send(request);
      return await http.Response.fromStream(streamed);
    } on PanelException {
      rethrow;
    } on Exception catch (e) {
      throw _mapTransportError(e);
    }
  }
}

PanelException _mapTransportError(Object error) {
  if (error is CertificateException) return const CertificateNotTrusted();
  if (error is HandshakeException &&
      '${error.osError?.message} ${error.message}'.contains(
        'CERTIFICATE_VERIFY_FAILED',
      )) {
    return const CertificateNotTrusted();
  }
  if (error is http.ClientException) {
    final text = error.message;
    if (text.contains('HandshakeException') ||
        text.contains('CERTIFICATE_VERIFY_FAILED') ||
        text.contains('CertificateException')) {
      return const CertificateNotTrusted();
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
  if (status >= 500 || status >= 300 && status < 400) {
    throw PanelNotAnswering(status: status);
  }
  throw ApiError(id: 'server.generic.$status', status: status);
}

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
