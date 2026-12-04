import 'json_object.dart';
import 'server_target.dart';

/// Packet-capture support of a server. Mirrors `captureCapabilities` in
/// `api/internal/handlers/server_capabilities.go`. [state] is `ready`,
/// `unsupported` or `unavailable`.
class CaptureCapabilities {
  const CaptureCapabilities({required this.enabled, required this.state});

  factory CaptureCapabilities.fromJson(JsonObject json) => CaptureCapabilities(
    enabled: json.boolean('enabled'),
    state: json.string('state'),
  );

  final bool enabled;
  final String state;
}

/// `GET /servers/{name}/capabilities`. Mirrors `serverCapabilities` in
/// `api/internal/handlers/server_capabilities.go`: what the server's
/// transports support, not what the caller may do.
class ServerCapabilities {
  const ServerCapabilities({required this.target, required this.capture});

  factory ServerCapabilities.fromJson(JsonObject json) => ServerCapabilities(
    target: ServerTarget.fromJson(json.object('target')),
    capture: CaptureCapabilities.fromJson(json.object('capture')),
  );

  final ServerTarget target;
  final CaptureCapabilities capture;
}
