import 'json_object.dart';
import 'server_target.dart';

/// `GET /servers/{name}/access`: what the signed-in user may do on one
/// server (Gameplane spec 039). Only [availableActions] is read; the legacy
/// `can*` booleans of the answer are ignored and never used as a fallback.
class ServerAccess {
  const ServerAccess({required this.target, required this.availableActions});

  factory ServerAccess.fromJson(JsonObject json) => ServerAccess(
    target: ServerTarget.fromJson(json.object('target')),
    availableActions: json.stringList('availableActions'),
  );

  final ServerTarget target;

  /// Action ids (see `ServerActions`) the user may perform now.
  final List<String> availableActions;

  /// True when [action] is in [availableActions].
  bool can(String action) => availableActions.contains(action);
}
