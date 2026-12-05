import 'json_object.dart';

/// How the console of a game talks: RCON lines, a pod terminal, or not at
/// all. Mirrors `resolveConsoleMode` of the dashboard (`web/src/lib/
/// capabilities.ts`).
enum ConsoleMode {
  rcon,
  pty,
  none;

  /// The mode of a `GameTemplate` object (`GET /servers/{name}/template`).
  static ConsoleMode fromTemplate(JsonObject template) {
    final spec = template.optObject('spec');
    final explicit = spec?.optString('consoleMode');
    if (explicit != null && explicit.isNotEmpty) {
      return values.firstWhere((m) => m.name == explicit, orElse: () => rcon);
    }
    final protocol = spec?.optObject('rcon')?.optString('protocol');
    if (protocol == 'cli') return pty;
    if (protocol != null && protocol.isNotEmpty && protocol != 'none') {
      return rcon;
    }
    return none;
  }
}

/// One Kubernetes event about a server (`GET /servers/{name}/events`).
/// Mirrors `PodEvent` in `api/internal/handlers/pod_events.go`.
class ServerEvent {
  const ServerEvent({
    required this.id,
    required this.time,
    required this.warning,
    required this.reason,
    required this.message,
  });

  factory ServerEvent.fromJson(JsonObject json) => ServerEvent(
    id: json.string('id'),
    time: json.dateTime('time'),
    warning: json.optString('type') == 'Warning',
    reason: json.optString('reason') ?? '',
    message: json.optString('message') ?? '',
  );

  final String id;
  final DateTime time;

  /// `type` is `Warning` (else `Normal`).
  final bool warning;
  final String reason;

  /// Empty when the user may not read the message text.
  final String message;
}

/// One entry of `GET /servers/{name}/players/banned`.
class BannedPlayer {
  const BannedPlayer({
    required this.name,
    this.reason,
    this.source,
    this.targets = const <String, String>{},
  });

  factory BannedPlayer.fromJson(JsonObject json) => BannedPlayer(
    name:
        json.optString('displayName') ??
        json.optString('name') ??
        json.optString('steamId') ??
        json.optString('uuid') ??
        '',
    reason: json.optString('reason'),
    source: json.optString('source'),
    targets: json.stringMap('targets'),
  );

  /// The name to show: the display name, else the name or an id.
  final String name;

  /// Opaque moderation targets by action id (`players.unban`); empty when
  /// the panel sent none.
  final Map<String, String> targets;
  final String? reason;
  final String? source;
}

/// A page of log history: `{text, before}`. [before] is the cursor of the
/// next older page, null at the start of the log.
class LogHistoryPage {
  const LogHistoryPage({required this.text, this.before});

  factory LogHistoryPage.fromJson(JsonObject json) => LogHistoryPage(
    text: json.optString('text') ?? '',
    before: json.optString('before'),
  );

  final String text;
  final String? before;
}
