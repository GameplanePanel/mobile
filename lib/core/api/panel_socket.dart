import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'edge_trust.dart';

/// A text WebSocket to the panel, as the live views use it.
abstract interface class PanelSocket {
  /// Text frames; done when the socket is closed (by either side).
  Stream<String> get messages;

  /// Sends one text frame.
  void send(String text);

  /// The close code the other side sent, once closed.
  int? get closeCode;

  /// Closes the socket and frees its connection.
  Future<void> close();
}

/// The panel answered the WebSocket upgrade with something else than `101`.
class SocketRefused implements Exception {
  const SocketRefused({
    required this.status,
    required this.contentType,
    required this.body,
  });

  final int status;
  final String contentType;
  final List<int> body;

  @override
  String toString() => 'SocketRefused($status)';
}

/// Opens a [PanelSocket]; [openWebSocket] is the real one.
typedef SocketOpener = Future<PanelSocket> Function(
  Uri url,
  Map<String, String> headers,
  Duration timeout,
);

const String _handshakeGuid = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';
const int _refusedBodyLimit = 16 * 1024;

/// Opens a WebSocket over `dart:io`. The scheme must be `wss`; TLS uses the
/// platform trust store only (no certificate callback; [trust], given by the
/// edge build only, adds the panel's pinned certificate as a trust anchor
/// and records a refused certificate), and a redirect is
/// never followed, so the session cookie goes nowhere else. The upgrade is
/// written out here (instead of `WebSocket.connect`) because that call
/// follows redirects.
Future<PanelSocket> openWebSocket(
  Uri url,
  Map<String, String> headers,
  Duration timeout, {
  PanelTrust? trust,
}) async {
  if (url.scheme != 'wss') {
    throw ArgumentError.value(url, 'url', 'only wss is allowed');
  }
  trust?.beginAttempt();
  final client = (trust?.httpClient() ?? HttpClient())
    ..connectionTimeout = timeout;
  try {
    final request = await client
        .openUrl('GET', url.replace(scheme: 'https'))
        .timeout(timeout);
    request.followRedirects = false;
    headers.forEach(request.headers.set);
    final random = Random.secure();
    final key = base64Encode([
      for (var i = 0; i < 16; i++) random.nextInt(256),
    ]);
    request.headers
      ..set(HttpHeaders.connectionHeader, 'Upgrade')
      ..set(HttpHeaders.upgradeHeader, 'websocket')
      ..set('Sec-WebSocket-Key', key)
      ..set('Sec-WebSocket-Version', '13');
    final response = await request.close().timeout(timeout);
    // `value` throws a StateError for a header sent twice: a broken
    // handshake, refused like any other.
    String upgrade;
    String? accept;
    try {
      upgrade = response.headers.value(HttpHeaders.upgradeHeader) ?? '';
      accept = response.headers.value('sec-websocket-accept');
    } on Error {
      upgrade = '';
      accept = null;
    }
    if (response.statusCode != HttpStatus.switchingProtocols ||
        upgrade.toLowerCase() != 'websocket' ||
        accept != _acceptFor(key)) {
      final body = <int>[];
      try {
        await for (final chunk in response.timeout(timeout)) {
          body.addAll(chunk);
          if (body.length > _refusedBodyLimit) break;
        }
      } on Exception {
        // The status is what matters; a broken body is ignored.
      }
      throw SocketRefused(
        status: response.statusCode == HttpStatus.switchingProtocols
            ? HttpStatus.badGateway
            : response.statusCode,
        contentType: response.headers.contentType?.mimeType ?? '',
        body: body,
      );
    }
    // The upgraded socket is owned, and closed, by the returned object.
    return _IoPanelSocket(
      WebSocket.fromUpgradedSocket(
        await response.detachSocket(),
        serverSide: false,
      )..pingInterval = const Duration(seconds: 30),
      client,
    );
  } on Object {
    client.close(force: true);
    rethrow;
  }
}

class _IoPanelSocket implements PanelSocket {
  _IoPanelSocket(this._ws, this._client);

  final WebSocket _ws;
  final HttpClient _client;

  @override
  late final Stream<String> messages = _ws
      .where((Object? frame) => frame is String)
      .cast<String>();

  @override
  void send(String text) => _ws.add(text);

  @override
  int? get closeCode => _ws.closeCode;

  @override
  Future<void> close() async {
    try {
      await _ws.close(WebSocketStatus.normalClosure);
    } on Exception {
      // Already closed or broken: the connection is dropped below anyway.
    } finally {
      _client.close(force: true);
    }
  }
}

String _acceptFor(String key) =>
    base64Encode(_sha1(utf8.encode('$key$_handshakeGuid')));

/// SHA-1 (RFC 3174), used only for the WebSocket handshake check.
List<int> _sha1(List<int> message) {
  int rotl(int v, int n) => ((v << n) | (v >> (32 - n))) & 0xFFFFFFFF;
  final length = message.length;
  final padded = <int>[...message, 0x80];
  while (padded.length % 64 != 56) {
    padded.add(0);
  }
  final bits = length * 8;
  for (var i = 7; i >= 0; i--) {
    padded.add((bits >> (i * 8)) & 0xFF);
  }
  var h0 = 0x67452301;
  var h1 = 0xEFCDAB89;
  var h2 = 0x98BADCFE;
  var h3 = 0x10325476;
  var h4 = 0xC3D2E1F0;
  final w = List<int>.filled(80, 0);
  for (var chunk = 0; chunk < padded.length; chunk += 64) {
    for (var i = 0; i < 16; i++) {
      final o = chunk + i * 4;
      w[i] =
          (padded[o] << 24) |
          (padded[o + 1] << 16) |
          (padded[o + 2] << 8) |
          padded[o + 3];
    }
    for (var i = 16; i < 80; i++) {
      w[i] = rotl(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
    }
    var a = h0;
    var b = h1;
    var c = h2;
    var d = h3;
    var e = h4;
    for (var i = 0; i < 80; i++) {
      final int f;
      final int k;
      if (i < 20) {
        f = (b & c) | ((~b & 0xFFFFFFFF) & d);
        k = 0x5A827999;
      } else if (i < 40) {
        f = b ^ c ^ d;
        k = 0x6ED9EBA1;
      } else if (i < 60) {
        f = (b & c) | (b & d) | (c & d);
        k = 0x8F1BBCDC;
      } else {
        f = b ^ c ^ d;
        k = 0xCA62C1D6;
      }
      final temp = (rotl(a, 5) + f + e + k + w[i]) & 0xFFFFFFFF;
      e = d;
      d = c;
      c = rotl(b, 30);
      b = a;
      a = temp;
    }
    h0 = (h0 + a) & 0xFFFFFFFF;
    h1 = (h1 + b) & 0xFFFFFFFF;
    h2 = (h2 + c) & 0xFFFFFFFF;
    h3 = (h3 + d) & 0xFFFFFFFF;
    h4 = (h4 + e) & 0xFFFFFFFF;
  }
  final out = Uint8List(20);
  ByteData.view(out.buffer)
    ..setUint32(0, h0)
    ..setUint32(4, h1)
    ..setUint32(8, h2)
    ..setUint32(12, h3)
    ..setUint32(16, h4);
  return out;
}
