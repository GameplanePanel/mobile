import '../api/edge_trust.dart';

/// A server in the last known list of a panel, kept for offline display.
class CachedServer {
  const CachedServer({
    required this.cluster,
    required this.namespace,
    required this.name,
    required this.uid,
    required this.state,
    this.players,
    this.playersMax,
    this.game,
  });

  factory CachedServer.fromJson(Map<String, Object?> json) => CachedServer(
    cluster: json['cluster']! as String,
    namespace: json['namespace']! as String,
    name: json['name']! as String,
    uid: json['uid']! as String,
    state: json['state']! as String,
    players: json['players'] as int?,
    playersMax: json['playersMax'] as int?,
    game: json['game'] as String?,
  );

  final String cluster;
  final String namespace;
  final String name;
  final String uid;
  final String state;
  final int? players;

  /// Most players the server takes, when known.
  final int? playersMax;

  /// Game template name (`spec.templateRef.name`), when known.
  final String? game;

  Map<String, Object?> toJson() => <String, Object?>{
    'cluster': cluster,
    'namespace': namespace,
    'name': name,
    'uid': uid,
    'state': state,
    'players': players,
    'playersMax': playersMax,
    'game': game,
  };
}

/// What the app keeps on the device about one panel. The session is not
/// part of this model: it lives only in the platform secure store.
class PanelConnection {
  const PanelConnection({
    required this.panelId,
    required this.address,
    required this.accountName,
    required this.instanceName,
    this.username = '',
    this.servers = const <CachedServer>[],
    this.serversFetchedAt,
    this.language,
    this.accentColors = const <int>[],
    this.trustedCertificate,
  });

  factory PanelConnection.fromJson(Map<String, Object?> json) {
    final servers = json['servers'] as List<Object?>? ?? const <Object?>[];
    final fetched = json['serversFetchedAt'] as String?;
    final accents = json['accentColors'] as List<Object?>? ?? const <Object?>[];
    return PanelConnection(
      panelId: json['panelId']! as String,
      address: json['address']! as String,
      accountName: json['accountName']! as String,
      instanceName: json['instanceName']! as String,
      username: json['username'] as String? ?? '',
      servers: <CachedServer>[
        for (final s in servers)
          CachedServer.fromJson((s! as Map<Object?, Object?>).cast()),
      ],
      serversFetchedAt: fetched == null ? null : DateTime.parse(fetched),
      language: json['language'] as String?,
      accentColors: <int>[for (final c in accents) c! as int],
      trustedCertificate: PinnedCertificate.tryParse(
        sha256: json['trustedCertificate'] as String?,
        derBase64: json['trustedCertificateDer'] as String?,
      ),
    );
  }

  /// Local identifier of this panel entry; also the per-panel folder and
  /// secure-store key.
  final String panelId;
  final String address;
  final String accountName;
  final String instanceName;

  /// The username typed at sign-in (empty for data stored before it was
  /// kept); [accountName] is the display name.
  final String username;

  /// Last known server list and when it was fetched.
  final List<CachedServer> servers;
  final DateTime? serversFetchedAt;

  /// Chosen language code, or null to follow the system.
  final String? language;

  /// Chosen accent colours as ARGB integers (the panel's, or the user's own).
  final List<int> accentColors;

  /// Edge build only: the certificate the user chose to trust for this panel
  /// (stored as its SHA-256 fingerprint and DER), or null. Release builds
  /// never use it. Data stored before it existed, or with only a
  /// fingerprint, has none: the user confirms the certificate again.
  final PinnedCertificate? trustedCertificate;

  static const Object _keep = Object();

  /// Copy with changes. The address cannot change: a new address is a new
  /// panel. Pass `null` for [language], [serversFetchedAt] or
  /// [trustedCertificate] to clear them; leave them out to keep them.
  PanelConnection copyWith({
    String? accountName,
    String? instanceName,
    String? username,
    List<CachedServer>? servers,
    Object? serversFetchedAt = _keep,
    Object? language = _keep,
    List<int>? accentColors,
    Object? trustedCertificate = _keep,
  }) => PanelConnection(
    panelId: panelId,
    address: address,
    accountName: accountName ?? this.accountName,
    instanceName: instanceName ?? this.instanceName,
    username: username ?? this.username,
    servers: servers ?? this.servers,
    serversFetchedAt: identical(serversFetchedAt, _keep)
        ? this.serversFetchedAt
        : serversFetchedAt as DateTime?,
    language: identical(language, _keep) ? this.language : language as String?,
    accentColors: accentColors ?? this.accentColors,
    trustedCertificate: identical(trustedCertificate, _keep)
        ? this.trustedCertificate
        : trustedCertificate as PinnedCertificate?,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'panelId': panelId,
    'address': address,
    'accountName': accountName,
    'instanceName': instanceName,
    'username': username,
    'servers': <Object?>[for (final s in servers) s.toJson()],
    'serversFetchedAt': serversFetchedAt?.toUtc().toIso8601String(),
    'language': language,
    'accentColors': accentColors,
    'trustedCertificate': ?trustedCertificate?.sha256,
    'trustedCertificateDer': ?trustedCertificate?.derBase64,
  };
}
