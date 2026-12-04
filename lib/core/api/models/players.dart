import 'json_object.dart';

/// What moderation the game supports. Mirrors `Capabilities` in
/// `agent/internal/players/players.go`.
class PlayerCapabilities {
  const PlayerCapabilities({
    required this.kick,
    required this.ban,
    required this.unban,
    required this.whitelist,
    required this.operators,
  });

  factory PlayerCapabilities.fromJson(JsonObject json) => PlayerCapabilities(
    kick: json.boolean('kick'),
    ban: json.boolean('ban'),
    unban: json.boolean('unban'),
    whitelist: json.boolean('whitelist'),
    operators: json.boolean('operators'),
  );

  final bool kick;
  final bool ban;
  final bool unban;
  final bool whitelist;
  final bool operators;
}

/// A player of the structured roster. Mirrors `Entry` in
/// `agent/internal/players/players.go`.
class PlayerEntry {
  const PlayerEntry({
    this.steamId,
    this.name,
    this.targets = const <String, String>{},
    this.faction,
    this.displayName,
  });

  factory PlayerEntry.fromJson(JsonObject json) => PlayerEntry(
    steamId: json.optString('steamId'),
    name: json.optString('name'),
    targets: json.stringMap('targets'),
    faction: json.optString('faction'),
    displayName: json.optString('displayName'),
  );

  /// Steam id, for games that report one.
  final String? steamId;

  /// Player name, when the game reports one.
  final String? name;

  /// Opaque moderation targets by action id (`players.kick`,
  /// `players.ban`); empty when the panel sent none.
  final Map<String, String> targets;
  final String? faction;
  final String? displayName;
}

/// `GET /servers/{name}/players`. Mirrors the snapshot of
/// `agent/internal/players/players.go` (`PlayersResp` in
/// `web/src/types.ts`), which the API passes through.
class PlayerList {
  const PlayerList({
    required this.online,
    required this.max,
    required this.players,
    required this.entries,
    required this.asOf,
    required this.capabilities,
  });

  factory PlayerList.fromJson(JsonObject json) => PlayerList(
    online: json.integer('online'),
    max: json.integer('max'),
    players: json.stringList('players'),
    entries: json.list('entries', PlayerEntry.fromJson),
    asOf: json.dateTime('asOf'),
    capabilities: PlayerCapabilities.fromJson(json.object('capabilities')),
  );

  /// Players online; -1 when the agent cannot tell.
  final int online;

  /// Player cap; -1 when the agent cannot tell.
  final int max;

  /// Player names.
  final List<String> players;

  /// Structured roster, for the games that provide one; empty otherwise.
  final List<PlayerEntry> entries;
  final DateTime asOf;
  final PlayerCapabilities capabilities;

  bool get onlineKnown => online >= 0;
  bool get maxKnown => max >= 0;
}
