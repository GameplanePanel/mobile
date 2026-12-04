/// Action ids of the per-server access model (Gameplane spec 039). The app
/// shows a control only when `ServerAccess.can` says yes for its id.
abstract final class ServerActions {
  static const serverView = 'server.view';
  static const eventsView = 'events.view';
  static const powerStart = 'power.start';
  static const powerStop = 'power.stop';
  static const powerRestart = 'power.restart';
  static const powerWake = 'power.wake';
  static const consoleSend = 'console.send';
  static const logsLive = 'logs.live';
  static const logsHistory = 'logs.history';
  static const playersRoster = 'players.roster';
  static const playersCount = 'players.count';
  static const playersKick = 'players.kick';
  static const playersBan = 'players.ban';
  static const playersBans = 'players.bans';
  static const playersUnban = 'players.unban';
  static const backupsView = 'backups.view';
  static const backupsCreate = 'backups.create';
}
