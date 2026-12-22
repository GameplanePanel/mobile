import 'json_object.dart';

/// The signed-in user, from `GET /users/me`. Mirrors `userDTO` in
/// `api/internal/handlers/users.go` (`User` in `web/src/types.ts`).
class PanelUser {
  const PanelUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.permissions,
    required this.permissionsByCluster,
  });

  factory PanelUser.fromJson(JsonObject json) {
    final byCluster = json.optObject('permissionsByCluster');
    return PanelUser(
      id: json.integer('id'),
      username: json.string('username'),
      displayName: json.optString('displayName') ?? '',
      role: json.string('role'),
      permissions: json.stringListMap('permissions'),
      permissionsByCluster: byCluster == null
          ? const {}
          : {
              for (final cluster in byCluster.keys)
                cluster: byCluster.stringListMap(cluster),
            },
    );
  }

  final int id;
  final String username;
  final String displayName;
  final String role;

  /// Namespace to permission names; `*` is cluster-wide.
  final Map<String, List<String>> permissions;

  /// Cluster to namespace to permission names.
  final Map<String, Map<String, List<String>>> permissionsByCluster;
}
