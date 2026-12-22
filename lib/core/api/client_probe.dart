part of 'client.dart';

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
