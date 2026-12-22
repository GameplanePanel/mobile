import 'game_server.dart';
import 'json_object.dart';
import 'server_target.dart';

/// One server of `GET /fleet/servers`. Mirrors `fleetResource` in
/// `api/internal/handlers/fleet.go`: the target and the `GameServer` object
/// under `resource`.
class FleetServer {
  const FleetServer({required this.target, required this.server});

  factory FleetServer.fromJson(JsonObject json) => FleetServer(
    target: ServerTarget.fromJson(json.object('target')),
    server: GameServer.fromJson(json.object('resource')),
  );

  final ServerTarget target;
  final GameServer server;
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
  });

  factory FleetServers.fromJson(JsonObject json) {
    return FleetServers(
      items: json.list('items', FleetServer.fromJson),
      partial: json.boolean('partial'),
      issues: json.list('issues', FleetIssue.fromJson),
    );
  }

  final List<FleetServer> items;
  final bool partial;
  final List<FleetIssue> issues;
}
