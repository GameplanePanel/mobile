import 'dart:io';
import 'dart:typed_data';

/// True in the edge (test) build only: `--dart-define=GAMEPLANE_EDGE=true`
/// in `.github/workflows/edge.yaml`. Release builds leave it false, so every
/// path below that depends on it is never taken there: no certificate
/// callback is set and TLS uses the platform trust store only.
const bool edgeBuild = bool.fromEnvironment('GAMEPLANE_EDGE');

/// What the Add panel screen shows of a certificate the phone does not
/// trust (edge build only).
class CertificateDetails {
  const CertificateDetails({
    required this.subject,
    required this.issuer,
    required this.validFrom,
    required this.validUntil,
    required this.sha256,
  });

  factory CertificateDetails.of(X509Certificate cert) => CertificateDetails(
    subject: cert.subject,
    issuer: cert.issuer,
    validFrom: cert.startValidity,
    validUntil: cert.endValidity,
    sha256: certificateFingerprint(cert.der),
  );

  final String subject;
  final String issuer;
  final DateTime validFrom;
  final DateTime validUntil;

  /// SHA-256 of the DER bytes, upper-case hex pairs joined by `:`.
  final String sha256;
}

/// SHA-256 fingerprint of a DER certificate: upper-case hex pairs joined by
/// `:` (the form browsers and `openssl x509 -fingerprint` show).
String certificateFingerprint(List<int> der) =>
    [for (final b in _sha256(der)) b.toRadixString(16).padLeft(2, '0')]
        .join(':')
        .toUpperCase();

/// TLS trust of one panel in the edge build. The certificate whose SHA-256
/// fingerprint equals [pinnedSha256] is accepted only for the panel's own
/// host and port; any other certificate the platform does not trust is
/// refused, and the last one refused is kept in [lastRefused] so the error
/// can show it.
class PanelTrust {
  PanelTrust(Uri baseUrl, {this.pinnedSha256})
    : _host = baseUrl.host.toLowerCase(),
      _port = baseUrl.port;

  final String _host;
  final int _port;

  /// The fingerprint the user chose to trust for this panel, or null.
  final String? pinnedSha256;

  /// The last certificate this trust refused, or null.
  CertificateDetails? lastRefused;

  /// A new `dart:io` client. Only in the edge build does it get a
  /// certificate callback; otherwise it is a plain `HttpClient`.
  HttpClient httpClient() {
    final client = HttpClient();
    if (edgeBuild) client.badCertificateCallback = _accept;
    return client;
  }

  bool _accept(X509Certificate cert, String host, int port) {
    final details = CertificateDetails.of(cert);
    final pin = pinnedSha256;
    if (pin != null &&
        host.toLowerCase() == _host &&
        port == _port &&
        details.sha256 == pin) {
      return true;
    }
    lastRefused = details;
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
