import '../../core/api/client.dart';
import '../../core/storage/panel_connection.dart';
import '../../ui/components/state_chip.dart';

/// The state chip of a server: sleeping and failed win over the phase.
ServerState serverStateOf(GameServer server) {
  if (server.phase == 'Failed') return ServerState.failed;
  if (server.asleep) return ServerState.sleeping;
  return switch (server.phase) {
    'Running' => ServerState.running,
    'Pending' || 'Starting' => ServerState.starting,
    'Stopping' => ServerState.stopping,
    'Stopped' || 'Suspended' => ServerState.stopped,
    _ => ServerState.unknown,
  };
}

/// A game name for display from a template name: `minecraft-java` gives
/// `Minecraft Java`.
String gameLabel(String templateName) => templateName
    .split(RegExp(r'[-_\s]+'))
    .where((w) => w.isNotEmpty)
    .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
    .join(' ');

/// Two letters for the game tile: the first letters of the first two words
/// of [game], else its first two letters, else of [name].
String initialsOf(String game, String name) {
  final source = game.trim().isEmpty ? name : game;
  final words = source
      .split(RegExp(r'[-_\s]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return '';
  if (words.length == 1) {
    final w = words.first;
    return (w.length >= 2 ? w.substring(0, 2) : w).toUpperCase();
  }
  return '${words[0][0]}${words[1][0]}'.toUpperCase();
}

/// One row of the server list, from the panel or from the last known list.
class ServerItem {
  const ServerItem({
    required this.target,
    required this.game,
    required this.state,
    this.playersOnline,
    this.playersMax,
    this.server,
  });

  factory ServerItem.fromFleet(FleetServer item) => ServerItem(
    target: item.target,
    game: gameLabel(item.server.templateName),
    state: serverStateOf(item.server),
    playersOnline: item.server.agent?.playersOnline,
    playersMax: item.server.agent?.playersMax,
    server: item.server,
  );

  factory ServerItem.fromCache(CachedServer cached, {bool unknown = false}) =>
      ServerItem(
        target: ServerTarget(
          cluster: cached.cluster,
          namespace: cached.namespace,
          name: cached.name,
          uid: cached.uid,
        ),
        game: gameLabel(cached.game ?? ''),
        state: unknown ? ServerState.unknown : ServerState.parse(cached.state),
        playersOnline: unknown ? null : cached.players,
        playersMax: cached.playersMax,
      );

  final ServerTarget target;

  /// Game for display; empty when unknown.
  final String game;
  final ServerState state;
  final int? playersOnline;
  final int? playersMax;

  /// The full object when it came from the panel in this run.
  final GameServer? server;

  /// CPU use of the container from 0 to 1; null when unknown (no limit, a
  /// stale heartbeat or a last known list).
  double? get cpuFraction {
    final a = server?.agent;
    if (a == null || a.stale || state == ServerState.unknown) return null;
    return _fraction(a.cpuMillicores, a.cpuLimitMillicores);
  }

  /// Memory use from 0 to 1; null when unknown.
  double? get memoryFraction {
    final a = server?.agent;
    if (a == null || a.stale || state == ServerState.unknown) return null;
    return _fraction(a.memoryBytes, a.memoryLimitBytes);
  }

  static double? _fraction(int? used, int? limit) =>
      used == null || limit == null || limit <= 0
      ? null
      : (used / limit).clamp(0.0, 1.0);

  String get name => target.name;
  String get cluster => target.cluster;
  String get initials => initialsOf(game, name);

  CachedServer toCache() => CachedServer(
    cluster: target.cluster,
    namespace: target.namespace,
    name: target.name,
    uid: target.uid,
    state: state.name,
    players: playersOnline,
    playersMax: playersMax,
    game: server?.templateName,
  );
}

/// "14/20", "14" or a dash.
String playersText(int? online, int? max) {
  if (online == null) return '–';
  return max == null ? '$online' : '$online/$max';
}
