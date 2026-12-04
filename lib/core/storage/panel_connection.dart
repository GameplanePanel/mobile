/// A server in the last known list of a panel, kept for offline display.
class CachedServer {
  const CachedServer({
    required this.cluster,
    required this.namespace,
    required this.name,
    required this.uid,
    required this.state,
    this.players,
  });

  factory CachedServer.fromJson(Map<String, Object?> json) => CachedServer(
    cluster: json['cluster']! as String,
    namespace: json['namespace']! as String,
    name: json['name']! as String,
    uid: json['uid']! as String,
    state: json['state']! as String,
    players: json['players'] as int?,
  );

  final String cluster;
  final String namespace;
  final String name;
  final String uid;
  final String state;
  final int? players;

  Map<String, Object?> toJson() => <String, Object?>{
    'cluster': cluster,
    'namespace': namespace,
    'name': name,
    'uid': uid,
    'state': state,
    'players': players,
  };
}

/// What the app keeps on the device about one panel. The device token is not
/// part of this model: it lives only in the platform secure store.
class PanelConnection {
  const PanelConnection({
    required this.panelId,
    required this.address,
    required this.accountName,
    required this.instanceName,
    required this.deviceId,
    this.servers = const <CachedServer>[],
    this.serversFetchedAt,
    this.language,
    this.accentColors = const <int>[],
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
      deviceId: json['deviceId']! as int,
      servers: <CachedServer>[
        for (final s in servers)
          CachedServer.fromJson((s! as Map<Object?, Object?>).cast()),
      ],
      serversFetchedAt: fetched == null ? null : DateTime.parse(fetched),
      language: json['language'] as String?,
      accentColors: <int>[for (final c in accents) c! as int],
    );
  }

  /// Local identifier of this panel entry; also the per-panel folder and
  /// secure-store key.
  final String panelId;
  final String address;
  final String accountName;
  final String instanceName;

  /// The panel's id of this device (`DeviceInfo.id`).
  final int deviceId;

  /// Last known server list and when it was fetched.
  final List<CachedServer> servers;
  final DateTime? serversFetchedAt;

  /// Chosen language code, or null to follow the system.
  final String? language;

  /// Chosen accent colours as ARGB integers (the panel's, or the user's own).
  final List<int> accentColors;

  static const Object _keep = Object();

  /// Copy with changes. The address cannot change: a new address is a new
  /// panel. Pass `null` for [language] or [serversFetchedAt] to clear them;
  /// leave them out to keep them.
  PanelConnection copyWith({
    String? accountName,
    String? instanceName,
    int? deviceId,
    List<CachedServer>? servers,
    Object? serversFetchedAt = _keep,
    Object? language = _keep,
    List<int>? accentColors,
  }) => PanelConnection(
    panelId: panelId,
    address: address,
    accountName: accountName ?? this.accountName,
    instanceName: instanceName ?? this.instanceName,
    deviceId: deviceId ?? this.deviceId,
    servers: servers ?? this.servers,
    serversFetchedAt: identical(serversFetchedAt, _keep)
        ? this.serversFetchedAt
        : serversFetchedAt as DateTime?,
    language: identical(language, _keep) ? this.language : language as String?,
    accentColors: accentColors ?? this.accentColors,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'panelId': panelId,
    'address': address,
    'accountName': accountName,
    'instanceName': instanceName,
    'deviceId': deviceId,
    'servers': <Object?>[for (final s in servers) s.toJson()],
    'serversFetchedAt': serversFetchedAt?.toUtc().toIso8601String(),
    'language': language,
    'accentColors': accentColors,
  };
}
