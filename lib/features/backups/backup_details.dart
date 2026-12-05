import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../ui/components/components.dart';
import '../../ui/downloads.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../../ui/theme/theme.dart';
import '../home/home_pane.dart' show backupPhase;
import '../session/session.dart';

/// What the user may do with one backup.
class BackupRights {
  const BackupRights({
    this.restoreExisting = false,
    this.restoreNew = false,
    this.download = false,
    this.delete = false,
  });

  final bool restoreExisting;
  final bool restoreNew;
  final bool download;
  final bool delete;

  bool get any => restoreExisting || restoreNew || download || delete;
}

/// The query that selects [cluster] and [namespace] on a collection route.
Map<String, String> scopeQuery(String cluster, String namespace) => {
  if (cluster.isNotEmpty && cluster != 'local') 'cluster': cluster,
  if (namespace.isNotEmpty) 'namespace': namespace,
};

/// The headers that bind a recovery call to the server and the backup the
/// user reviewed (`X-Gameplane-Server-UID`, `X-Gameplane-Backup-UID`).
Map<String, String> recoveryHeaders({String? serverUid, String? backupUid}) => {
  if (serverUid != null && serverUid.isNotEmpty)
    'X-Gameplane-Server-UID': serverUid,
  if (backupUid != null && backupUid.isNotEmpty)
    'X-Gameplane-Backup-UID': backupUid,
};

enum _RestoreChoice { existing, newServer }

/// One backup (`Backup` object [backup] of [cluster]): times, size,
/// destination, snapshot, then Restore (`POST /restores`: onto the server,
/// or for a volume snapshot to a new server with a name), Download
/// (`GET /backups/{name}:download?format=tar.gz|zip`) and Delete (`DELETE
/// /backups/{name}`). [serverUid] is the uid of the backup's server, when
/// known, which binds an in-place restore to it. [onChanged] runs after a
/// restore started or the backup was deleted.
class BackupDetailsScreen extends StatelessWidget {
  const BackupDetailsScreen({
    required this.backup,
    required this.cluster,
    required this.rights,
    this.serverUid,
    this.onChanged,
    super.key,
  });

  final J backup;
  final String cluster;
  final BackupRights rights;
  final String? serverUid;
  final VoidCallback? onChanged;

  String get _name => backup.at('metadata.name').s;
  String get _namespace => backup.at('metadata.namespace').s;
  String get _server => backup.at('spec.serverRef.name').s;
  bool get _snapshot => backup.at('spec.strategy').os == 'volume-snapshot';
  Map<String, String> get _query => scopeQuery(cluster, _namespace);

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final c = context.colors;
    final phase = backup.at('status.phase').s;
    final done = phase == 'Succeeded';
    final (label, tone) = backupPhase(t, phase);
    final started = backup.at('status.startTime').time;
    final completed = backup.at('status.completionTime').time;
    final created = backup.at('metadata.creationTimestamp').time;
    final size = backup.at('status.size').os;
    final repo = backup.at('spec.repoRef.name').os;
    final snapshot =
        backup.at('status.snapshotID').os ??
        backup.at('status.volumeSnapshotName').os;
    final schedule = backup.at('spec.origin.scheduleName').os;
    final message = backup.at('status.message').os;
    final canRestore =
        done && (_snapshot ? rights.restoreNew : rights.restoreExisting);
    return GpPage(
      title: t.text('mobile.backup.details'),
      body: GpListBody(
        top: 16,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _server,
                  style: GpText.sheetTitle.copyWith(color: c.foreground),
                ),
              ),
              GpTag(label: label, tone: tone),
            ],
          ),
          if (phase == 'Failed' && message != null && message.isNotEmpty)
            GpBanner(
              kind: GpBannerKind.error,
              title: t.text('mobile.backup.failed'),
              body: message,
            ),
          GpGroup(
            children: [
              GpInfoRow(
                label: t.text('mobile.backup.created'),
                value: formatWhen(t, created),
              ),
              if (started != null)
                GpInfoRow(
                  label: t.text('mobile.backup.started'),
                  value: formatWhen(t, started),
                ),
              if (completed != null)
                GpInfoRow(
                  label: t.text('mobile.backup.completed'),
                  value: formatWhen(t, completed),
                ),
              if (size != null && size.isNotEmpty)
                GpInfoRow(
                  label: t.text('mobile.backup.size'),
                  value: sizeText(size),
                ),
              GpInfoRow(
                label: t.text('mobile.backup.kind'),
                value: schedule == null || schedule.isEmpty
                    ? t.text('mobile.backups.kind_manual')
                    : t.text('mobile.backups.kind_scheduled'),
              ),
              if (repo != null)
                GpInfoRow(
                  label: t.text('mobile.backup.destination'),
                  value: repo,
                ),
              if (snapshot != null && snapshot.isNotEmpty)
                GpInfoRow(
                  label: t.text('mobile.backup.snapshot'),
                  value: snapshot,
                  mono: true,
                  onCopy: () => copyText(context, snapshot),
                  copyLabel: t.text('mobile.backup.copy_snapshot'),
                ),
            ],
          ),
          if (canRestore)
            GpButton(
              label: t.text('mobile.backup.restore'),
              onPressed: () => unawaited(_restore(context)),
            ),
          if (done && rights.download && !_snapshot)
            GpButton(
              label: t.text('mobile.common.download'),
              kind: GpButtonKind.secondary,
              onPressed: () => unawaited(_download(context)),
            ),
          if (rights.delete)
            GpButton(
              label: t.text('mobile.backup.delete'),
              kind: GpButtonKind.danger,
              onPressed: () => unawaited(_delete(context)),
            ),
        ],
      ),
    );
  }

  Future<void> _restore(BuildContext context) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final choice = await showActionsSheet<_RestoreChoice>(
      context,
      title: t.text('mobile.backup.restore_title'),
      body: t.text('mobile.backup.restore_body'),
      actions: [
        if (!_snapshot && rights.restoreExisting)
          GpOption(
            value: _RestoreChoice.existing,
            title: t.text(
              'mobile.backup.restore_existing',
              args: {'name': _server},
            ),
            subtitle: t.text('mobile.backup.restore_existing_body'),
            icon: GpIcons.restore,
          ),
        if (_snapshot && rights.restoreNew)
          GpOption(
            value: _RestoreChoice.newServer,
            title: t.text('mobile.backup.restore_new'),
            subtitle: t.text(
              'mobile.backup.restore_new_body',
              args: {'name': _server},
            ),
            icon: GpIcons.plus,
          ),
      ],
    );
    if (choice == null || !context.mounted) return;
    var target = _server;
    if (choice == _RestoreChoice.newServer) {
      final name = TextEditingController(text: '$_server-restored');
      try {
        final ok = await showFormSheet<bool>(
          context,
          title: t.text('mobile.backup.restore_new'),
          body: t.text(
            'mobile.backup.restore_new_body',
            args: {'name': _server},
          ),
          submitLabel: t.text('mobile.backup.restore'),
          listen: [name],
          canSubmit: () =>
              RegExp(r'^[a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?$')
                  .hasMatch(name.text.trim()),
          fields: (context, refresh) => [
            GpTextField(
              label: t.text('mobile.backup.new_name'),
              controller: name,
              placeholder: '$_server-restored',
              helper: t.text('mobile.create.name_helper'),
            ),
          ],
          onSubmit: () async {
            await _createRestore(session, name.text.trim());
            return true;
          },
        );
        if (ok != true || !context.mounted) return;
        target = name.text.trim();
      } finally {
        name.dispose();
      }
    } else {
      final ok = await showConfirmSheet(
        context,
        title: t.text(
          'mobile.backup.restore_confirm_title',
          args: {'name': _server},
        ),
        body: t.text('mobile.backup.restore_confirm_body'),
        confirmLabel: t.text('mobile.backup.restore'),
      );
      if (!ok || !context.mounted) return;
      final done = await runCall(
        context,
        () => _createRestore(session, target),
      );
      if (!done || !context.mounted) return;
    }
    showToast(
      context,
      t.text('mobile.backup.restore_started', args: {'name': target}),
    );
    onChanged?.call();
    // Beside the list on a tablet there is nothing to go back to.
    if (!PaneEmbed.of(context)) Navigator.of(context).pop<void>();
  }

  Future<void> _createRestore(PanelSession session, String server) =>
      session.client.call(
        'POST',
        '/restores',
        query: _query,
        headers: recoveryHeaders(
          serverUid: _snapshot ? null : serverUid,
          backupUid: backup.at('metadata.uid').os,
        ),
        body: {
          'apiVersion': 'gameplane.local/v1alpha1',
          'kind': 'Restore',
          'metadata': {'generateName': 'restore-'},
          'spec': {
            'backupRef': {'name': _name},
            'serverRef': {'name': server},
          },
        },
      );

  Future<void> _download(BuildContext context) async {
    final t = I18nScope.of(context);
    final size = backup.at('status.size').os;
    final format = await showActionsSheet<String>(
      context,
      title: t.text('mobile.backup.download_title'),
      body: [
        if (size != null && size.isNotEmpty)
          t.text('mobile.backup.download_size', args: {'size': sizeText(size)}),
        t.text('mobile.backup.download_warning'),
      ].join('\n\n'),
      actions: [
        GpOption(
          value: 'tar.gz',
          title: '.tar.gz',
          subtitle: t.text('mobile.backup.format_targz'),
          icon: GpIcons.archive,
        ),
        GpOption(
          value: 'zip',
          title: '.zip',
          subtitle: t.text('mobile.backup.format_zip'),
          icon: GpIcons.archive,
        ),
      ],
    );
    if (format == null || !context.mounted) return;
    final client = SessionScope.read(context).client;
    await runDownload(
      context,
      '$_name.$format',
      (out) => client.downloadTo(
        '/backups/${Uri.encodeComponent(_name)}:download',
        out,
        query: <String, Object>{..._query, 'format': format},
      ),
    );
  }

  Future<void> _delete(BuildContext context) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.backup.delete_title'),
      body: t.text('mobile.backup.delete_body'),
      confirmLabel: t.text('mobile.backup.delete'),
    );
    if (!ok || !context.mounted) return;
    final done = await runCall(
      context,
      () => session.client.call(
        'DELETE',
        '/backups/${Uri.encodeComponent(_name)}',
        query: _query,
      ),
      success: t.text('mobile.backup.deleted'),
    );
    if (!done || !context.mounted) return;
    onChanged?.call();
    // Beside the list on a tablet there is nothing to go back to.
    if (!PaneEmbed.of(context)) Navigator.of(context).pop<void>();
  }
}
