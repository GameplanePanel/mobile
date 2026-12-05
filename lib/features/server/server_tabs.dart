import 'server_controller.dart';
import '../../core/api/client.dart';

/// The tabs of the Server screen.
enum ServerTab {
  overview,
  console,
  logs,
  players,
  backups;

  String get messageId => 'mobile.server.tab_$name';

  /// The tab is shown when the user may use any of what it does.
  bool visible(ServerController c) => switch (this) {
    overview => true,
    console => c.can(ServerActions.consoleSend),
    logs => c.can(ServerActions.logsLive) || c.can(ServerActions.logsHistory),
    players =>
      c.can(ServerActions.playersRoster) ||
          c.can(ServerActions.playersCount) ||
          c.can(ServerActions.playersBans),
    backups => c.can(ServerActions.backupsView),
  };
}

/// The tabs [controller] allows. Until the access is known only Overview.
List<ServerTab> visibleTabs(ServerController controller) => [
  for (final tab in ServerTab.values)
    if (tab.visible(controller)) tab,
];
