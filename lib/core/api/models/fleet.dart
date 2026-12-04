import 'game_server.dart';
import 'json_object.dart';
import 'server_target.dart';

/// What the caller may do with one server, from the `access` of a fleet
/// item. Mirrors `fleetServerAccess` in `api/internal/handlers/fleet.go`.
class FleetServerAccess {
  const FleetServerAccess({
    required this.canWrite,
    required this.canControl,
    required this.canConsole,
    required this.canDelete,
    required this.isOwner,
    required this.isCollaborator,
  });

  factory FleetServerAccess.fromJson(JsonObject json) => FleetServerAccess(
    canWrite: json.boolean('canWrite'),
    canControl: json.boolean('canControl'),
    canConsole: json.boolean('canConsole'),
    canDelete: json.boolean('canDelete'),
    isOwner: json.boolean('isOwner'),
    isCollaborator: json.boolean('isCollaborator'),
  );

  final bool canWrite;
  final bool canControl;
  final bool canConsole;
  final bool canDelete;
  final bool isOwner;
  final bool isCollaborator;
}

/// One server of `GET /fleet/servers`. Mirrors `fleetResource` in
/// `api/internal/handlers/fleet.go`: the target, the `GameServer` object
/// under `resource`, the namespace permission names the caller holds and,
/// for servers, the per-server access.
class FleetServer {
  const FleetServer({
    required this.target,
    required this.server,
    required this.permissions,
    this.access,
  });

  factory FleetServer.fromJson(JsonObject json) => FleetServer(
    target: ServerTarget.fromJson(json.object('target')),
    server: GameServer.fromJson(json.object('resource')),
    permissions: json.stringList('permissions'),
    access: json.optObject('access') == null
        ? null
        : FleetServerAccess.fromJson(json.object('access')),
  );

  final ServerTarget target;
  final GameServer server;
  final List<String> permissions;
  final FleetServerAccess? access;

  /// True when the caller holds [permission] in this server's namespace.
  bool can(String permission) =>
      permissions.contains(permission) || permissions.contains('*');
}

/// A cluster or namespace the fleet read could not fully answer for.
/// Mirrors `fleetIssue` in `api/internal/handlers/fleet.go`.
class FleetIssue {
  const FleetIssue({
    required this.cluster,
    required this.code,
    required this.message,
    this.namespace,
  });

  factory FleetIssue.fromJson(JsonObject json) => FleetIssue(
    cluster: json.string('cluster'),
    namespace: json.optString('namespace'),
    code: json.string('code'),
    message: json.string('message'),
  );

  final String cluster;
  final String? namespace;
  final String code;
  final String message;
}

/// Answer of `GET /fleet/servers`. Mirrors `fleetResult[T]` in
/// `api/internal/handlers/fleet.go`. [partial] is true when some clusters
/// did not answer; [issues] says which.
class FleetServers {
  const FleetServers({
    required this.items,
    required this.partial,
    required this.issues,
    required this.totalReturned,
  });

  factory FleetServers.fromJson(JsonObject json) {
    final items = json.list('items', FleetServer.fromJson);
    return FleetServers(
      items: items,
      partial: json.boolean('partial'),
      issues: json.list('issues', FleetIssue.fromJson),
      totalReturned: json.optInteger('totalReturned') ?? items.length,
    );
  }

  final List<FleetServer> items;
  final bool partial;
  final List<FleetIssue> issues;
  final int totalReturned;
}
