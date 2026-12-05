import 'edge_trust.dart';

/// Failures of a call to a panel. The caller maps each type to one screen
/// state (spec 047, contracts/app.md "Behaviour rules").
sealed class PanelException implements Exception {
  const PanelException();
}

/// The panel answered with a Gameplane error: a JSON body carrying a
/// localizable message id (`messageId` in the RFC 9457 document, see
/// `api/internal/httperr`). The app looks [id] up in its language pack and
/// falls back to [detail], the English text.
class ApiError extends PanelException {
  const ApiError({
    required this.id,
    required this.status,
    this.args = const <String, Object?>{},
    this.detail,
  });

  /// Registry id, for example `server.not_found` or `server.generic.403`.
  final String id;

  /// HTTP status of the response.
  final int status;

  /// Arguments of the message.
  final Map<String, Object?> args;

  /// English text of the error, when the panel sent one.
  final String? detail;

  /// On a per-server route: the server does not exist or the user may not
  /// see it (the panel answers `404` for both).
  bool get isNotFoundOrHidden => status == 404;

  /// The server is visible but this action is not allowed.
  bool get isForbidden => status == 403;

  @override
  String toString() => 'ApiError($status, $id)';
}

/// A `5xx` whose body is not a Gameplane JSON error, such as a proxy error
/// page: the panel itself is not answering.
class PanelNotAnswering extends PanelException {
  const PanelNotAnswering({required this.status});

  final int status;

  @override
  String toString() => 'PanelNotAnswering($status)';
}

/// A `401` on a request that carried the session (it ended, after 12 hours
/// or a sign-out elsewhere). The caller signs the panel out locally (wipes
/// its session) and shows the sign-in screen.
class SignedOut extends PanelException {
  const SignedOut();

  @override
  String toString() => 'SignedOut';
}

/// The panel could not be reached: no network, DNS failure, refused or reset
/// connection, or no answer within the timeout.
class CannotReachPanel extends PanelException {
  const CannotReachPanel();

  @override
  String toString() => 'CannotReachPanel';
}

/// The TLS handshake failed: the certificate is not trusted by the platform
/// trust store. Release builds have no "trust anyway"; the edge build lets
/// the user trust [certificate] for this one panel (see `edge_trust.dart`).
class CertificateNotTrusted extends PanelException {
  const CertificateNotTrusted({this.certificate});

  /// The refused certificate, captured by the edge build only; always null
  /// in release builds.
  final CertificateDetails? certificate;

  @override
  String toString() => 'CertificateNotTrusted';
}
