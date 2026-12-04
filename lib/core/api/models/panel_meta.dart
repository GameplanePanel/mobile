import 'json_object.dart';

/// The `alerts` part of [PanelMeta]. Mirrors `mobileAlertsMeta` in
/// `api/internal/handlers/mobile.go`.
class AlertsMeta {
  const AlertsMeta({
    required this.available,
    required this.iosClosedApp,
    required this.relayUrl,
  });

  factory AlertsMeta.fromJson(JsonObject json) => AlertsMeta(
    available: json.boolean('available'),
    iosClosedApp: json.boolean('iosClosedApp'),
    relayUrl: json.optString('relayUrl') ?? '',
  );

  final bool available;
  final bool iosClosedApp;
  final String relayUrl;
}

/// `GET /mobile/v1/meta`. Mirrors `mobileMeta` in
/// `api/internal/handlers/mobile.go`.
class PanelMeta {
  const PanelMeta({
    required this.apiLevel,
    required this.minAppLevel,
    required this.instanceName,
    required this.languages,
    required this.defaultLanguage,
    required this.alerts,
  });

  factory PanelMeta.fromJson(JsonObject json) => PanelMeta(
    apiLevel: json.integer('apiLevel'),
    minAppLevel: json.integer('minAppLevel'),
    instanceName: json.optString('instanceName') ?? '',
    languages: json.stringList('languages'),
    defaultLanguage: json.optString('defaultLanguage') ?? 'en',
    alerts: json.optObject('alerts') == null
        ? const AlertsMeta(available: false, iosClosedApp: false, relayUrl: '')
        : AlertsMeta.fromJson(json.object('alerts')),
  );

  final int apiLevel;
  final int minAppLevel;
  final String instanceName;
  final List<String> languages;
  final String defaultLanguage;
  final AlertsMeta alerts;
}
