import 'server_controller.dart';
import '../../core/api/client.dart';

/// The tabs of the Server screen.
enum ServerTab {
  overview,
  console,
  logs,
  players,
  files,
  mods,
  modpacks,
  backups,
  events,
  settings;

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
    files => c.can(ServerActions.filesList),
    mods || modpacks => c.can(ServerActions.contentView),
    backups => c.can(ServerActions.backupsView),
    events => c.can(ServerActions.eventsView),
    settings =>
      ServerActions.settingsSections.any(
            (s) => c.can(ServerActions.settingsView(s)),
          ) ||
          c.can(ServerActions.schedulesView) ||
          c.can(ServerActions.membersView),
  };
}

/// The tabs [controller] allows. Until the access is known only Overview.
List<ServerTab> visibleTabs(ServerController controller) => [
  for (final tab in ServerTab.values)
    if (tab.visible(controller)) tab,
];
