import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:gameplane/core/api/edge_trust.dart';

/// Reason given to tests that only mean something in the edge build.
const String edgeOnly =
    'edge build only: run with --dart-define=GAMEPLANE_EDGE=true';

/// Reason given to tests of the release behaviour.
const String releaseOnly = 'release build only: run without GAMEPLANE_EDGE';

/// Test certificates in `test/fixtures/edge_trust/`, made once with openssl
/// (P-256 keys used by these tests only, valid for 100 years):
///
/// - `pinned`: self-signed, CN "Gameplane test panel", IP SAN 127.0.0.1
///   (`pinned.der` is the same certificate in DER).
/// - `other`: another self-signed certificate with IP SAN 127.0.0.1.
/// - `wrong_san`: self-signed, DNS SAN `panel.invalid` only.
/// - `forged_chain.pem`: a leaf for 127.0.0.1 issued in the name of the
///   pinned certificate (same issuer name and authority key id) but signed
///   by another key (`forged.key` is the leaf's key), followed by the
///   pinned certificate itself: the forged chain of the review of PR 14.
const String fixtureDir = 'test/fixtures/edge_trust';

/// `openssl x509 -noout -fingerprint -sha256` of each fixture.
const String pinnedSha256 =
    '07:73:2B:8D:AD:F5:95:E5:78:63:97:F5:BF:6D:37:60:'
    '96:66:61:71:65:A1:4E:DC:E3:08:22:CF:51:3A:99:2D';
const String otherSha256 =
    '96:AD:B4:41:CA:11:FD:0E:F0:EC:2F:0E:25:59:A2:A0:'
    '0F:45:F5:AD:A9:C2:96:EF:C0:C5:B1:A7:DB:7B:22:EF';
const String wrongSanSha256 =
    'B8:2A:A2:50:48:7C:39:DE:D8:6A:88:26:8A:A6:62:55:'
    '06:94:53:48:2B:51:08:B7:E2:6C:A0:82:C5:18:B8:59';
const String forgedLeafSha256 =
    '20:DC:C7:37:9F:6B:FA:0B:F8:59:61:FE:FE:94:AE:C2:'
    '81:0C:E3:C2:21:B2:39:43:CB:6D:4F:57:8E:79:93:D4';

File fixture(String name) => File('$fixtureDir/$name');

/// DER bytes of the pinned fixture certificate.
Uint8List pinnedDer() => fixture('pinned.der').readAsBytesSync();

/// The pinned fixture certificate as a pin.
PinnedCertificate pinnedPin() => PinnedCertificate.fromDer(pinnedDer());

/// The first certificate of a PEM fixture as a pin.
PinnedCertificate pinOfPem(String name) {
  const begin = '-----BEGIN CERTIFICATE-----';
  final text = fixture(name).readAsStringSync();
  final body = text
      .substring(text.indexOf(begin) + begin.length, text.indexOf('-----END'))
      .replaceAll(RegExp(r'\s'), '');
  return PinnedCertificate.fromDer(base64Decode(body));
}

/// A local HTTPS server on 127.0.0.1 that answers every request with a
/// Gameplane `/auth/providers` body (`200`, no sign-in method).
class TlsPanelServer {
  TlsPanelServer._(this._server);

  /// Starts a server presenting the PEM certificate chain [chain] with the
  /// private key [key] (fixture file names).
  static Future<TlsPanelServer> start({
    required String chain,
    required String key,
  }) async {
    final context = SecurityContext()
      ..useCertificateChainBytes(fixture(chain).readAsBytesSync())
      ..usePrivateKeyBytes(fixture(key).readAsBytesSync());
    final http = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      context,
    );
    final server = TlsPanelServer._(http);
    http.listen(
      (request) async {
        server.requests++;
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write('{"providers":[]}');
        await request.response.close();
      },
      // A handshake the client refused ends here.
      onError: (Object _) {},
    );
    return server;
  }

  final HttpServer _server;

  /// Requests that got through the handshake.
  int requests = 0;

  int get port => _server.port;

  /// The panel address, as typed on Add panel.
  String get address => 'https://127.0.0.1:$port';

  Future<void> close() => _server.close(force: true);
}

/// `GET /auth/providers` of [server] through [client]; the status code.
Future<int> getProviders(HttpClient client, TlsPanelServer server) async {
  final request = await client.getUrl(
    Uri.parse('${server.address}/auth/providers'),
  );
  final response = await request.close();
  await response.drain<void>();
  return response.statusCode;
}
