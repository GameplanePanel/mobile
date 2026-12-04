import 'json_object.dart';

/// Identity of one game server on the panel: `target` of a fleet resource
/// and of the capabilities answer. Mirrors `fleetTarget` in
/// `api/internal/handlers/fleet.go`.
class ServerTarget {
  const ServerTarget({
    required this.cluster,
    required this.namespace,
    required this.name,
    required this.uid,
  });

  factory ServerTarget.fromJson(JsonObject json) => ServerTarget(
    cluster: json.string('cluster'),
    namespace: json.string('namespace'),
    name: json.string('name'),
    uid: json.string('uid'),
  );

  final String cluster;
  final String namespace;
  final String name;
  final String uid;

  /// Query parameters that select this server on routes such as
  /// `/servers/{name}` (`cluster` is left out for the home cluster).
  Map<String, String> get query => <String, String>{
    if (cluster != 'local') 'cluster': cluster,
    'namespace': namespace,
  };

  @override
  bool operator ==(Object other) =>
      other is ServerTarget &&
      other.cluster == cluster &&
      other.namespace == namespace &&
      other.name == name &&
      other.uid == uid;

  @override
  int get hashCode => Object.hash(cluster, namespace, name, uid);
}
