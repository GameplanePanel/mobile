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

part 'client_probe.dart';
part 'client_routes.dart';
part 'client_transfer.dart';
part 'client_transport.dart';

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

/// HTTP client of one panel. Authenticated requests carry
/// `Cookie: gameplane_session=<token>`, plus `X-Gameplane-CSRF` on every
/// mutation; TLS uses the platform trust store only (no certificate
/// callback is installed), except in the edge build, whose client for this
/// panel also has [trustedCertificate] as a trust anchor (chain and host
/// name are still verified, see [PanelTrust]); bodies are JSON;
/// every request ends within [timeout]. Failures are thrown as
/// [PanelException]s.
class PanelClient extends _PanelTransport with _PanelRoutes, _PanelTransfers {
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
    required super.baseUrl,
    required super.readSession,
    required super.httpClient,
    required super.timeout,
    required super.onSignedOut,
    required super.socketOpener,
    required super.trust,
  });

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
}
