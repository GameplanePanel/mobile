import 'json_object.dart';

/// A device row. Mirrors `Device` in `api/internal/auth/devices.go`
/// (`GET /users/me/devices` and the `device` of a sign-in reply).
class DeviceInfo {
  const DeviceInfo({
    required this.id,
    required this.name,
    required this.platform,
    required this.tokenPrefix,
    required this.createdAt,
    required this.alerts,
    required this.current,
    this.lastUsedAt,
  });

  factory DeviceInfo.fromJson(JsonObject json) => DeviceInfo(
    id: json.integer('id'),
    name: json.string('name'),
    platform: json.string('platform'),
    tokenPrefix: json.string('tokenPrefix'),
    createdAt: json.dateTime('createdAt'),
    lastUsedAt: json.optDateTime('lastUsedAt'),
    alerts: json.boolean('alerts'),
    current: json.boolean('current'),
  );

  /// Reads the answer of `GET /users/me/devices`: a JSON list of devices.
  static List<DeviceInfo> listFromJson(Object? decoded) {
    if (decoded is! List<Object?>) {
      throw const FormatException('response is not a list');
    }
    return List<DeviceInfo>.unmodifiable([
      for (var i = 0; i < decoded.length; i++)
        DeviceInfo.fromJson(JsonObject.of(decoded[i], '[$i]')),
    ]);
  }

  final int id;
  final String name;
  final String platform;
  final String tokenPrefix;
  final DateTime createdAt;
  final DateTime? lastUsedAt;
  final bool alerts;
  final bool current;
}

/// Reply of a device sign-in (`POST /auth/device/login` and `/exchange`).
/// The token is shown once, so the caller stores it right away.
class DeviceSignIn {
  const DeviceSignIn({required this.token, required this.device});

  factory DeviceSignIn.fromJson(JsonObject json) => DeviceSignIn(
    token: json.string('token'),
    device: DeviceInfo.fromJson(json.object('device')),
  );

  final String token;
  final DeviceInfo device;
}
