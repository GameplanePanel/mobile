part of 'client.dart';

/// The state of a [PanelClient] and the requests every route is built on.
abstract class _PanelTransport {
  _PanelTransport({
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
           // The abort of a request only works once it is connected, so
           // connecting has its own limit.
           IOClient(
             (trust?.httpClient() ?? HttpClient())..connectionTimeout = timeout,
           ),
       _openSocket =
           socketOpener ??
           (trust == null
               ? openWebSocket
               : (url, headers, timeout) =>
                     openWebSocket(url, headers, timeout, trust: trust));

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

  /// The stored session; throws [SignedOut] when there is none.
  Future<PanelSession> _requireSession() async {
    final session = await readSession?.call();
    if (session == null || session.sessionToken.isEmpty) {
      throw const SignedOut();
    }
    return session;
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
    if (authenticated) {
      await _checkAuthenticated(response);
    } else {
      _throwForStatus(response);
    }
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
    if (authenticated) session = await _requireSession();
    final abort = Completer<void>();
    final request =
        http.AbortableRequest(
            method,
            _uri(path, query),
            abortTrigger: abort.future,
          )
          // A redirect would resend the cookie to another place; none is followed.
          ..followRedirects = false
          ..headers['Accept'] = 'application/problem+json, application/json';
    if (session != null) {
      request.headers.addAll(
        _sessionHeaders(session, csrf: method != 'GET' && method != 'HEAD'),
      );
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
    final limit = Timer(timeout, abort.complete);
    try {
      final streamed = await _http.send(request);
      return await http.Response.fromStream(streamed);
    } on PanelException {
      rethrow;
    } on Exception catch (e) {
      throw _mapTransportError(e, _trust?.lastRefused);
    } finally {
      limit.cancel();
    }
  }
}

/// The session cookie, plus the CSRF header when [csrf] is true.
Map<String, String> _sessionHeaders(
  PanelSession session, {
  required bool csrf,
}) => <String, String>{
  'Cookie': 'gameplane_session=${session.sessionToken}',
  if (csrf) 'X-Gameplane-CSRF': session.csrf,
};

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
