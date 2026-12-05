import 'client.dart';

/// What the app reads of `GET /admin/installation`: the panel's release and
/// its display name. The route needs a signed-in user and no permission
/// (`perm: ""` in `api/internal/rbac/rbac.go`), so it is read only after
/// sign-in and never shown before it (FR-006).
class PanelInstallation {
  const PanelInstallation({required this.version, required this.instanceName});

  factory PanelInstallation.fromJson(JsonObject json) => PanelInstallation(
    version: json.optString('version') ?? '',
    instanceName: json.optString('instanceName') ?? '',
  );

  /// Release of the panel, such as `v0.7.0` or `0.7.0-beta.1`; `dev` or empty
  /// on a development build.
  final String version;
  final String instanceName;
}

extension PanelInfoRoutes on PanelClient {
  /// `GET /admin/installation`.
  Future<PanelInstallation> installation() async {
    final json = JsonObject.of(await getJson('/admin/installation'));
    return PanelInstallation.fromJson(json);
  }

  /// `GET /auth/locale`: the panel's default language tag (the only field).
  /// Public, so it shows nothing the login page does not.
  Future<String?> defaultLanguage() async {
    final json = JsonObject.of(await getJson('/auth/locale'));
    final tag = json.optString('defaultLanguage');
    return tag == null || tag.isEmpty ? null : tag;
  }
}
