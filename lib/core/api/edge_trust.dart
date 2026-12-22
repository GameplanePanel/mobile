import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

/// True in the edge (test) build only: `--dart-define=GAMEPLANE_EDGE=true`
/// in `.github/workflows/edge.yaml`. Release builds leave it false, so every
/// path below that depends on it is never taken there: no security context
/// of the app's own, no certificate callback, and TLS uses the platform
/// trust store only.
const bool edgeBuild = bool.fromEnvironment('GAMEPLANE_EDGE');

/// What the Add panel screen shows of a certificate the phone does not
/// trust (edge build only). It is the certificate at which chain
/// verification failed: the panel's own certificate or an authority that
/// issued it.
class CertificateDetails {
  CertificateDetails({
    required this.subject,
    required this.issuer,
    required this.validFrom,
    required this.validUntil,
    required List<int> der,
  }) : der = Uint8List.fromList(der),
       sha256 = certificateFingerprint(der);

  factory CertificateDetails.of(X509Certificate cert) => CertificateDetails(
    subject: cert.subject,
    issuer: cert.issuer,
    validFrom: cert.startValidity,
    validUntil: cert.endValidity,
    der: cert.der,
  );

  /// Set by whoever made the certificate; shown only as a hint.
  final String subject;
  final String issuer;
  final DateTime validFrom;
  final DateTime validUntil;

  /// The DER bytes; kept so the certificate can be pinned.
  final Uint8List der;

  /// SHA-256 of [der], upper-case hex pairs joined by `:`.
  final String sha256;

  /// This certificate as a pin.
  PinnedCertificate get pin => PinnedCertificate._(der, sha256);
}

/// A certificate the user chose to trust for one panel (edge build only):
/// its DER bytes and their SHA-256 fingerprint. It becomes a trust anchor
/// of that panel's own [SecurityContext] ([PanelTrust]); it is never
/// accepted from a certificate callback.
class PinnedCertificate {
  PinnedCertificate._(this.der, this.sha256);

  /// A pin of the DER certificate [der].
  factory PinnedCertificate.fromDer(List<int> der) {
    final bytes = Uint8List.fromList(der);
    return PinnedCertificate._(bytes, certificateFingerprint(bytes));
  }

  /// The pin stored in `connection.json` ([toJson] fields), or null when
  /// there is none, the DER is missing (data stored when only the
  /// fingerprint was kept: the user confirms the certificate again) or the
  /// fingerprint does not match the DER.
  static PinnedCertificate? tryParse({String? sha256, String? derBase64}) {
    if (sha256 == null || derBase64 == null) return null;
    final Uint8List der;
    try {
      der = base64Decode(derBase64);
    } on FormatException {
      return null;
    }
    if (der.isEmpty) return null;
    final pin = PinnedCertificate.fromDer(der);
    return pin.sha256 == sha256 ? pin : null;
  }

  final Uint8List der;

  /// SHA-256 of [der], upper-case hex pairs joined by `:`.
  final String sha256;

  /// Base64 of [der], as stored in `connection.json`.
  String get derBase64 => base64Encode(der);

  /// [der] as one PEM `CERTIFICATE` block.
  String get pem {
    final b64 = derBase64;
    final out = StringBuffer('-----BEGIN CERTIFICATE-----\n');
    for (var i = 0; i < b64.length; i += 64) {
      out
        ..write(b64.substring(i, i + 64 > b64.length ? b64.length : i + 64))
        ..write('\n');
    }
    out.write('-----END CERTIFICATE-----\n');
    return out.toString();
  }

  @override
  bool operator ==(Object other) =>
      other is PinnedCertificate && other.sha256 == sha256;

  @override
  int get hashCode => sha256.hashCode;

  @override
  String toString() => 'PinnedCertificate($sha256)';
}

/// SHA-256 fingerprint of a DER certificate: upper-case hex pairs joined by
/// `:` (the form browsers and `openssl x509 -fingerprint` show).
String certificateFingerprint(List<int> der) => [
  for (final b in crypto.sha256.convert(der).bytes)
    b.toRadixString(16).padLeft(2, '0'),
].join(':').toUpperCase();

/// TLS trust of one panel in the edge build.
///
/// The [pinned] certificate is added as a trust anchor to a security
/// context of this panel only (next to the platform roots), so BoringSSL
/// still verifies the whole chain, the validity dates and the host name:
/// a chain that does not lead to the pinned certificate, or a certificate
/// that does not name the address the app uses, is refused.
///
/// The certificate callback never accepts anything: it only records the
/// refused certificate of the panel's own host and port in [lastRefused],
/// so the error can show it. Call [beginAttempt] before each request or
/// handshake so an older capture is never shown.
class PanelTrust {
  PanelTrust(Uri baseUrl, {this.pinned})
    : _host = baseUrl.host.toLowerCase(),
      _port = baseUrl.port;

  final String _host;
  final int _port;

  /// The certificate the user chose to trust for this panel, or null.
  final PinnedCertificate? pinned;

  /// The certificate refused during the current attempt, or null.
  CertificateDetails? lastRefused;

  /// The context shared by every client of this panel: the platform roots,
  /// plus [pinned] when there is one. A pin that cannot be read (damaged
  /// data) is left out, so the panel is refused and can be trusted again.
  late final SecurityContext _context = _makeContext(pinned);

  static SecurityContext _makeContext(PinnedCertificate? pin) {
    if (pin == null) return SecurityContext(withTrustedRoots: true);
    try {
      return SecurityContext(withTrustedRoots: true)
        ..setTrustedCertificatesBytes(utf8.encode(pin.pem));
    } on TlsException {
      return SecurityContext(withTrustedRoots: true);
    }
  }

  /// Forgets the certificate captured by an earlier attempt.
  void beginAttempt() => lastRefused = null;

  /// A new `dart:io` client. Only in the edge build does it get this
  /// panel's security context and the capturing callback; otherwise it is a
  /// plain `HttpClient` on the platform trust store.
  HttpClient httpClient() {
    if (!edgeBuild) return HttpClient();
    return HttpClient(context: _context)..badCertificateCallback = _capture;
  }

  /// Always false: a certificate is trusted only through [_context].
  bool _capture(X509Certificate cert, String host, int port) {
    if (host.toLowerCase() == _host && port == _port) {
      lastRefused = CertificateDetails.of(cert);
    }
    return false;
  }
}
