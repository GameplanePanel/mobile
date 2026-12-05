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
  static const backupsDelete = 'backups.delete';
  static const backupsDownload = 'backups.download';
  static const restoresView = 'restores.view';
  static const restoresApplyExisting = 'restores.applyExisting';
  static const restoresCreateNew = 'restores.createNew';
  static const restoresUpload = 'restores.upload';
  static const schedulesView = 'schedules.view';
  static const schedulesCreate = 'schedules.create';
  static const schedulesEdit = 'schedules.edit';
  static const schedulesPause = 'schedules.pause';
  static const schedulesResume = 'schedules.resume';
  static const schedulesRetention = 'schedules.retention';
  static const schedulesRetarget = 'schedules.retarget';
  static const schedulesDelete = 'schedules.delete';
  static const playersOperators = 'players.operators';
  static const allowlistView = 'allowlist.view';
  static const allowlistAdd = 'allowlist.add';
  static const allowlistRemove = 'allowlist.remove';
  static const actionsRun = 'actions.run';
  static const metricsView = 'metrics.view';
  static const logsDownload = 'logs.download';
  static const filesList = 'files.list';
  static const filesStat = 'files.stat';
  static const filesRead = 'files.read';
  static const filesDownload = 'files.download';
  static const filesWrite = 'files.write';
  static const filesCreate = 'files.create';
  static const filesUpload = 'files.upload';
  static const filesMkdir = 'files.mkdir';
  static const filesRename = 'files.rename';
  static const filesDelete = 'files.delete';
  static const filesArchiveCreate = 'files.archiveCreate';
  static const filesArchiveDownload = 'files.archiveDownload';
  static const contentView = 'content.view';
  static const contentBrowse = 'content.browse';
  static const contentInstall = 'content.install';
  static const contentUpdate = 'content.update';
  static const contentInstallUrl = 'content.installUrl';
  static const contentUpload = 'content.upload';
  static const contentRemove = 'content.remove';
  static const contentPackInstall = 'content.packInstall';
  static const contentPackReplace = 'content.packReplace';
  static const contentPackRemove = 'content.packRemove';
  static const membersView = 'members.view';
  static const membersInvite = 'members.invite';
  static const membersEdit = 'members.edit';
  static const membersRemove = 'members.remove';
  static const tunnelCredentialsReplace = 'tunnelCredentials.replace';
  static const tunnelCredentialsRemove = 'tunnelCredentials.remove';
  static const networkMappingsAdd = 'network.mappings.add';
  static const networkMappingsEdit = 'network.mappings.edit';
  static const networkMappingsRemove = 'network.mappings.remove';
  static const sftpConnect = 'sftp.connect';

  /// The sections of server Settings with their own view and edit ids
  /// (`settings.<section>.view` / `.edit`).
  static const settingsSections = [
    'general',
    'version',
    'game',
    'resources',
    'networking',
    'environment',
    'lifecycle',
    'placement',
    'security',
  ];

  static String settingsView(String section) => 'settings.$section.view';
  static String settingsEdit(String section) => 'settings.$section.edit';
}
