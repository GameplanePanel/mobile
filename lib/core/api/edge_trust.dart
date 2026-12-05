import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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
String certificateFingerprint(List<int> der) =>
    [for (final b in _sha256(der)) b.toRadixString(16).padLeft(2, '0')]
        .join(':')
        .toUpperCase();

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

const List<int> _k = [
  0x428a2f98,
  0x71374491,
  0xb5c0fbcf,
  0xe9b5dba5,
  0x3956c25b,
  0x59f111f1,
  0x923f82a4,
  0xab1c5ed5,
  0xd807aa98,
  0x12835b01,
  0x243185be,
  0x550c7dc3,
  0x72be5d74,
  0x80deb1fe,
  0x9bdc06a7,
  0xc19bf174,
  0xe49b69c1,
  0xefbe4786,
  0x0fc19dc6,
  0x240ca1cc,
  0x2de92c6f,
  0x4a7484aa,
  0x5cb0a9dc,
  0x76f988da,
  0x983e5152,
  0xa831c66d,
  0xb00327c8,
  0xbf597fc7,
  0xc6e00bf3,
  0xd5a79147,
  0x06ca6351,
  0x14292967,
  0x27b70a85,
  0x2e1b2138,
  0x4d2c6dfc,
  0x53380d13,
  0x650a7354,
  0x766a0abb,
  0x81c2c92e,
  0x92722c85,
  0xa2bfe8a1,
  0xa81a664b,
  0xc24b8b70,
  0xc76c51a3,
  0xd192e819,
  0xd6990624,
  0xf40e3585,
  0x106aa070,
  0x19a4c116,
  0x1e376c08,
  0x2748774c,
  0x34b0bcb5,
  0x391c0cb3,
  0x4ed8aa4a,
  0x5b9cca4f,
  0x682e6ff3,
  0x748f82ee,
  0x78a5636f,
  0x84c87814,
  0x8cc70208,
  0x90befffa,
  0xa4506ceb,
  0xbef9a3f7,
  0xc67178f2,
];

/// SHA-256 (FIPS 180-4), used only for certificate fingerprints.
Uint8List _sha256(List<int> message) {
  const mask = 0xFFFFFFFF;
  int rotr(int v, int n) => ((v >> n) | (v << (32 - n))) & mask;
  final length = message.length;
  final padded = <int>[...message, 0x80];
  while (padded.length % 64 != 56) {
    padded.add(0);
  }
  final bits = length * 8;
  for (var i = 7; i >= 0; i--) {
    padded.add((bits >> (i * 8)) & 0xFF);
  }
  final h = <int>[
    0x6a09e667,
    0xbb67ae85,
    0x3c6ef372,
    0xa54ff53a,
    0x510e527f,
    0x9b05688c,
    0x1f83d9ab,
    0x5be0cd19,
  ];
  final w = List<int>.filled(64, 0);
  for (var chunk = 0; chunk < padded.length; chunk += 64) {
    for (var i = 0; i < 16; i++) {
      final o = chunk + i * 4;
      w[i] =
          (padded[o] << 24) |
          (padded[o + 1] << 16) |
          (padded[o + 2] << 8) |
          padded[o + 3];
    }
    for (var i = 16; i < 64; i++) {
      final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
      final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & mask;
    }
    var a = h[0];
    var b = h[1];
    var c = h[2];
    var d = h[3];
    var e = h[4];
    var f = h[5];
    var g = h[6];
    var hh = h[7];
    for (var i = 0; i < 64; i++) {
      final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final ch = (e & f) ^ ((~e & mask) & g);
      final t1 = (hh + s1 + ch + _k[i] + w[i]) & mask;
      final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final t2 = (s0 + maj) & mask;
      hh = g;
      g = f;
      f = e;
      e = (d + t1) & mask;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & mask;
    }
    h[0] = (h[0] + a) & mask;
    h[1] = (h[1] + b) & mask;
    h[2] = (h[2] + c) & mask;
    h[3] = (h[3] + d) & mask;
    h[4] = (h[4] + e) & mask;
    h[5] = (h[5] + f) & mask;
    h[6] = (h[6] + g) & mask;
    h[7] = (h[7] + hh) & mask;
  }
  final out = Uint8List(32);
  final view = ByteData.view(out.buffer);
  for (var i = 0; i < 8; i++) {
    view.setUint32(i * 4, h[i]);
  }
  return out;
}
