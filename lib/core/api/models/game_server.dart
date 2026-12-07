import 'json_object.dart';

/// One address players connect to. Mirrors `GameServerEndpoint` in
/// `operator/api/v1alpha1/gameserver_types.go` (`status.endpoints[]`).
class GameServerEndpoint {
  const GameServerEndpoint({
    required this.name,
    required this.host,
    required this.port,
    this.protocol,
    this.private = false,
    this.serviceAddress,
    this.tunnelProvider,
  });

  factory GameServerEndpoint.fromJson(JsonObject json) => GameServerEndpoint(
    name: json.string('name'),
    host: json.string('host'),
    port: json.integer('port'),
    protocol: json.optString('protocol'),
    private: json.boolean('private'),
    serviceAddress: json.optString('serviceAddress'),
    tunnelProvider: json.optString('tunnelProvider'),
  );

  final String name;
  final String host;
  final int port;
  final String? protocol;

  /// True for a tailnet-private address that is not reachable from the
  /// internet.
  final bool private;

  /// The Service's own (cluster) address, when the operator reports it.
  final String? serviceAddress;

  /// Set on an address published through a tunnel (frp, Tailscale, playit).
  final String? tunnelProvider;

  /// `host:port`, the text a player types into the game (an IPv6 host in
  /// brackets).
  String get address {
    final literal = host.contains(':') && !host.startsWith('[')
        ? '[$host]'
        : host;
    return '$literal:$port';
  }

  /// The address is one a player can use: the web dashboard's rule
  /// (`connectionAddress` in `web/src/lib/connectionAddress.ts`). No host
  /// yet, or a NodePort paired with the cluster-internal address before
  /// the operator reports a distinct player host, is not.
  bool usable({String? expose}) {
    if (host.isEmpty ||
        host == 'None' ||
        RegExp(r'[\s/?#@\\]').hasMatch(host)) {
      return false;
    }
    if (port < 1 || port > 65535) return false;
    final provider = tunnelProvider;
    final tunnel = provider != null && provider.isNotEmpty;
    final service = serviceAddress;
    if (expose == 'NodePort' &&
        !tunnel &&
        (service == null || service.isEmpty || host == service)) {
      return false;
    }
    return true;
  }
}

/// One entry of `status.conditions` (a Kubernetes condition). Only the parts
/// the app shows are kept.
class GameServerCondition {
  const GameServerCondition({
    required this.type,
    required this.status,
    this.reason,
    this.message,
  });

  factory GameServerCondition.fromJson(JsonObject json) => GameServerCondition(
    type: json.string('type'),
    status: json.string('status'),
    reason: json.optString('reason'),
    message: json.optString('message'),
  );

  final String type;

  /// `True`, `False` or `Unknown`.
  final String status;
  final String? reason;
  final String? message;
}

/// Heartbeat values the agent reports in `status.agent`. Mirrors
/// `AgentStatus` in `operator/api/v1alpha1/gameserver_types.go`; the API
/// blanks the numbers and sets [stale] when the heartbeat is older than 60
/// seconds (`gateStaleAgent` in `api/internal/handlers/resources.go`). A null
/// number means unknown: show a dash, not zero.
class GameServerAgent {
  const GameServerAgent({
    this.playersOnline,
    this.playersMax,
    this.gameVersion,
    this.cpuMillicores,
    this.cpuLimitMillicores,
    this.memoryBytes,
    this.memoryLimitBytes,
    this.diskUsedBytes,
    this.diskTotalBytes,
    this.stale = false,
  });

  factory GameServerAgent.fromJson(JsonObject json) => GameServerAgent(
    playersOnline: json.optInteger('playersOnline'),
    playersMax: json.optInteger('playersMax'),
    gameVersion: json.optString('gameVersion'),
    cpuMillicores: json.optInteger('cpuMillicores'),
    cpuLimitMillicores: json.optInteger('cpuLimitMillicores'),
    memoryBytes: json.optInteger('memoryBytes'),
    memoryLimitBytes: json.optInteger('memoryLimitBytes'),
    diskUsedBytes: json.optInteger('diskUsedBytes'),
    diskTotalBytes: json.optInteger('diskTotalBytes'),
    stale: json.boolean('stale'),
  );

  final int? playersOnline;
  final int? playersMax;
  final String? gameVersion;
  final int? cpuMillicores;
  final int? cpuLimitMillicores;
  final int? memoryBytes;
  final int? memoryLimitBytes;
  final int? diskUsedBytes;
  final int? diskTotalBytes;

  /// True when the heartbeat is too old for the numbers to be current.
  final bool stale;
}

/// A game server as the panel returns it (`GET /servers/{name}` and the
/// `resource` of a fleet item). The wire shape is the Kubernetes
/// `GameServer` object (`GameServer` in
/// `operator/api/v1alpha1/gameserver_types.go`, typed on the web as
/// `GameServer` in `web/src/types.ts`); only what the app shows is kept:
/// name, phase, players, resource use, join address and failure reason.
class GameServer {
  const GameServer({
    required this.name,
    required this.namespace,
    required this.uid,
    required this.templateName,
    required this.phase,
    required this.suspended,
    required this.asleep,
    required this.endpoints,
    required this.conditions,
    this.createdAt,
    this.agent,
    this.ownerId,
    this.ownerName,
    this.spec = const {},
  });

  /// [json] is the Kubernetes object: `metadata`, `spec` and `status`.
  /// `metadata.name` is required; `status` may be absent on a server the
  /// operator has not reconciled yet (phase `Pending`).
  factory GameServer.fromJson(JsonObject json) {
    final meta = json.object('metadata');
    final spec = json.optObject('spec');
    final status = json.optObject('status');
    final annotations = meta.optObject('annotations');
    return GameServer(
      name: meta.string('name'),
      namespace: meta.optString('namespace') ?? '',
      uid: meta.optString('uid') ?? '',
      createdAt: meta.optDateTime('creationTimestamp'),
      templateName: spec?.optObject('templateRef')?.optString('name') ?? '',
      suspended: spec?.boolean('suspend') ?? false,
      phase: status?.optString('phase') ?? 'Pending',
      asleep: status?.optObject('idle')?.boolean('asleep') ?? false,
      agent: status?.optObject('agent') == null
          ? null
          : GameServerAgent.fromJson(status!.object('agent')),
      endpoints:
          status?.list('endpoints', GameServerEndpoint.fromJson) ?? const [],
      conditions:
          status?.list('conditions', GameServerCondition.fromJson) ?? const [],
      ownerId: int.tryParse(
        annotations?.optString('gameplane.local/owner-id') ?? '',
      ),
      ownerName: annotations?.optString('gameplane.local/owner'),
      spec: spec?.raw ?? const {},
    );
  }

  final String name;
  final String namespace;
  final String uid;
  final DateTime? createdAt;

  /// `spec.templateRef.name`: the game template the server runs.
  final String templateName;

  /// `spec.suspend`: the user's power switch (true when stopped on purpose).
  final bool suspended;

  /// `status.phase`: `Pending`, `Starting`, `Running`, `Stopping`,
  /// `Stopped`, `Suspended` or `Failed`. Kept as text so a phase added by a
  /// newer panel does not break parsing.
  final String phase;

  /// `status.idle.asleep`: the operator put the server to sleep because no
  /// player was on it.
  final bool asleep;
  final GameServerAgent? agent;
  final List<GameServerEndpoint> endpoints;
  final List<GameServerCondition> conditions;

  /// The owner's user id and name (annotations `gameplane.local/owner-id`
  /// and `gameplane.local/owner`): share links, transfer and wipe are the
  /// owner's.
  final int? ownerId;
  final String? ownerName;

  /// The whole `spec` as decoded, for the values the Settings list shows.
  final Map<String, Object?> spec;

  /// First address players connect to, or null when none is published yet
  /// or it is not one a player can use (see [GameServerEndpoint.usable]).
  GameServerEndpoint? get joinEndpoint {
    final first = endpoints.firstOrNull;
    if (first == null) return null;
    final networking = spec['networking'];
    final expose = networking is Map<Object?, Object?>
        ? networking['expose']
        : null;
    return first.usable(expose: expose is String ? expose : null)
        ? first
        : null;
  }

  /// Why the server failed: the message (or reason) of the `Ready` condition
  /// when it is `False`. Null unless [phase] is `Failed` or the volume failed
  /// to provision; a sleeping or still starting server has no failure.
  String? get failureReason {
    if (phase != 'Failed') {
      final ready = conditions.where((c) => c.type == 'Ready').firstOrNull;
      if (ready?.reason != 'PVCProvisioningFailed') return null;
    }
    for (final c in conditions) {
      if (c.type != 'Ready' || c.status != 'False') continue;
      final m = c.message;
      final text = (m != null && m.isNotEmpty) ? m : c.reason;
      if (text != null && text.isNotEmpty) return text;
    }
    return null;
  }
}
