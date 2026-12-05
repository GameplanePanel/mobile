import 'json_object.dart';
import 'server_target.dart';

/// `GET /servers/{name}/access`: what the signed-in user may do on one
/// server (Gameplane spec 039). [availableActions] decides every button
/// ([fullSettings] only opens the whole-object editors); the legacy
/// `can*` booleans of the answer are ignored and never used as a fallback.
class ServerAccess {
  const ServerAccess({
    required this.target,
    required this.availableActions,
    this.fullSettings = false,
  });

  factory ServerAccess.fromJson(JsonObject json) => ServerAccess(
    target: ServerTarget.fromJson(json.object('target')),
    availableActions: json.stringList('availableActions'),
    fullSettings: json.raw['fullSettings'] == true,
  );

  final ServerTarget target;

  /// Action ids (see `ServerActions`) the user may perform now.
  final List<String> availableActions;

  /// `fullSettings`: the user may change the whole server object
  /// (`PUT /servers/{name}`), which the environment variables and health
  /// checks need; the typed settings sections have no field for them.
  final bool fullSettings;

  /// True when [action] is in [availableActions].
  bool can(String action) => availableActions.contains(action);
}
