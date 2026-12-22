import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/messages.dart';
import '../../ui/navigation.dart';
import '../../ui/theme/theme.dart';
import '../backups/backup_details.dart';
import '../backups/restore_upload.dart';
import 'backups_controller.dart';
import 'settings/cron_text.dart';
import 'settings/schedules_page.dart';
import 'panel_error_banner.dart';

/// The Backups tab: the schedule line (tap for Scheduled backups), this
/// server's backups with status, size and time (tap for details: restore,
/// download, delete), and Upload (`restores.upload`) and Back up now
/// (`backups.create`; with more than one destination a sheet picks one).
/// While a restore of the server runs a banner replaces the buttons.
class BackupsTab extends StatelessWidget {
  const BackupsTab({
    required this.controller,
    required this.serverName,
    required this.toast,
    super.key,
  });

  final BackupsController controller;
  final String serverName;
  final GpToastController toast;

  Future<void> _backUp(
    BuildContext context, {
    bool confirm = true,
    String? to,
  }) async {
    var destination = to;
    if (confirm) {
      final list = controller.destinations;
      if (list.length > 1) {
        destination = await pickOption<String>(
          context,
          title: context.t('mobile.backups.choose_destination'),
          options: [
            for (final d in list)
              GpOption(value: d, title: d, icon: GpIcons.database),
          ],
        );
        if (destination == null || !context.mounted) return;
      } else {
        destination = list.firstOrNull;
      }
      final ok = await showConfirmSheet(
        context,
        title: context.t('mobile.backups.confirm.title', {'name': serverName}),
        body: destination == null
            ? context.t('mobile.backups.confirm.body')
            : context.t('mobile.backups.confirm.body_destination', {
                'destination': destination,
              }),
        confirmLabel: context.t('mobile.backups.confirm.action'),
        confirmKind: GpButtonKind.primary,
      );
      if (!ok || !context.mounted) return;
    }
    final result = await controller.backUpNow(destination);
    if (!context.mounted) return;
    switch (result) {
      case BackupStart.started:
        toast.show(
          GpToastData(message: context.t('mobile.backups.toast_started')),
        );
      case BackupStart.noDestination:
        break;
      case BackupStart.failed:
        final error = controller.startError;
        final forbidden = error is ApiError && error.isForbidden;
        String? reason;
        if (error != null) {
          final text = panelErrorText(I18nScope.of(context), error);
          reason = forbidden ? text.title : (text.body ?? text.title);
        }
        toast.show(
          GpToastData(
            message: [
              context.t('mobile.backups.toast_failed'),
              ?reason,
            ].join('\n'),
            error: true,
            actionLabel: forbidden ? null : context.t('mobile.common.retry'),
            onAction: forbidden
                ? null
                : () {
                    if (!context.mounted) return;
                    unawaited(
                      _backUp(context, confirm: false, to: destination),
                    );
                  },
          ),
        );
    }
  }

  Future<void> _open(BuildContext context, Backup b) => pushScreen<void>(
    context,
    BackupDetailsScreen(
      backup: controller.raw(b),
      cluster: controller.target.cluster,
      serverUid: controller.target.uid,
      rights: BackupRights(
        restoreExisting: controller.can(ServerActions.restoresApplyExisting),
        restoreNew: controller.can(ServerActions.restoresCreateNew),
        download: controller.can(ServerActions.backupsDownload),
        delete: controller.can(ServerActions.backupsDelete),
      ),
      onChanged: () => unawaited(controller.refresh()),
    ),
  );

  Future<void> _upload(BuildContext context) => pushScreen<void>(
    context,
    RestoreUploadScreen(
      target: controller.target,
      template: controller.templateName,
      onStarted: () => unawaited(controller.refresh()),
    ),
  );

  Future<void> _openSchedule(BuildContext context) async {
    await pushScreen<void>(
      context,
      SchedulesPage(target: controller.target, can: controller.can),
    );
    unawaited(controller.refresh());
  }

  Widget _scheduleLine(BuildContext context) {
    final t = I18nScope.of(context);
    final s = controller.schedule;
    final String title;
    final String? subtitle;
    if (s == null) {
      title = t.text('mobile.backups.no_schedule');
      subtitle = t.text('mobile.backups.no_schedule_body');
    } else {
      final cron = s.at('spec.schedule').s;
      title = describeCron(t, cron) ?? cron;
      final next = s.at('status.nextScheduleTime').time;
      subtitle = [
        if (s.at('spec.suspend').b)
          t.text('mobile.schedule.paused')
        else if (next != null)
          t.text(
            'mobile.backups.next_run',
            args: {'when': formatWhen(t, next)},
          ),
        ?s.at('spec.repoRef.name').os,
      ].join(' · ');
    }
    return GpGroup(
      children: [
        GpListRow(
          leading: const GpLeadingTile(icon: GpIcons.calendar),
          title: title,
          subtitle: subtitle,
          chevron: true,
          onPressed: () => unawaited(_openSchedule(context)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final ctl = controller;
      final error = ctl.error;
      final backups = ctl.backups;
      final restoring = ctl.restoring != null;
      final children = <Widget>[
        if (restoring)
          GpBanner(
            kind: GpBannerKind.warning,
            title: context.t('mobile.backups.restoring.title'),
            body: context.t('mobile.backups.restoring.body'),
          ),
        if (error != null) PanelErrorBanner(error: error),
        if (!ctl.loading && ctl.can(ServerActions.schedulesView))
          _scheduleLine(context),
        if (ctl.loading)
          const Column(
            children: [
              GpSkeleton(height: 64, radius: 12),
              SizedBox(height: 12),
              GpSkeleton(height: 64, radius: 12),
            ],
          )
        else if (backups.isEmpty) ...[
          const SizedBox(height: 28),
          GpEmptyState(
            icon: GpIcons.archive,
            title: context.t('mobile.backups.empty.title'),
            body: context.t('mobile.backups.empty.body'),
          ),
          if (ctl.destinations.isEmpty)
            GpNoticeCard(
              icon: GpIcons.database,
              title: context.t('mobile.backups.no_destination.title'),
              body: context.t('mobile.backups.no_destination.body'),
            ),
        ] else
          _BackupList(
            backups: backups,
            onOpen: restoring ? null : (b) => unawaited(_open(context, b)),
          ),
      ];
      final canStart = ctl.canCreate && ctl.destinations.isNotEmpty;
      final canUpload = ctl.can(ServerActions.restoresUpload);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              itemCount: children.length,
              itemBuilder: (context, i) => children[i],
              separatorBuilder: (context, i) => const SizedBox(height: 12),
            ),
          ),
          if (restoring || ctl.loading)
            const SizedBox.shrink()
          else if (!ctl.canCreate && !canUpload)
            GpNoticeBar(text: context.t('mobile.backups.read_only'))
          else if (canStart || canUpload)
            GpActionBar(
              children: [
                if (canUpload)
                  GpButton(
                    label: context.t('mobile.backups.upload'),
                    kind: GpButtonKind.secondary,
                    onPressed: () => unawaited(_upload(context)),
                  ),
                if (canStart)
                  GpButton(
                    label: context.t(
                      ctl.running
                          ? 'mobile.backups.running_button'
                          : 'mobile.backups.back_up_now',
                    ),
                    busy: ctl.starting,
                    onPressed: ctl.running
                        ? null
                        : () => unawaited(_backUp(context)),
                  ),
              ],
            ),
        ],
      );
    },
  );
}

class _BackupList extends StatelessWidget {
  const _BackupList({required this.backups, required this.onOpen});

  final List<Backup> backups;
  final void Function(Backup backup)? onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(GpSpace.cardRadius),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < backups.length; i++) ...[
            if (i > 0) Container(height: 1, color: c.separator),
            _BackupRow(
              backup: backups[i],
              onPressed: onOpen == null ? null : () => onOpen!(backups[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _BackupRow extends StatelessWidget {
  const _BackupRow({required this.backup, required this.onPressed});

  final Backup backup;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = I18nScope.of(context);
    final phase = backup.phase;
    final failed = phase == 'Failed';
    final running = phase == 'Running' || phase == 'Pending';
    final (statusText, statusColor, tileColor, icon) = failed
        ? (
            context.t('mobile.backups.status_failed'),
            c.dangerSoftForeground,
            c.dangerSoft,
            GpIcons.close,
          )
        : running
        ? (
            context.t('mobile.backups.status_running_label'),
            c.warningSoftForeground,
            c.warningSoft,
            GpIcons.refresh,
          )
        : (
            context.t('mobile.backups.status_usable'),
            c.successSoftForeground,
            c.successSoft,
            GpIcons.check,
          );
    final at = backup.startedAt ?? backup.createdAt;
    final title = running
        ? context.t('mobile.backups.status_running')
        : at == null
        ? backup.name
        : whenText(t, at);
    final parts = <String>[
      if (running)
        _startedText(context, at)
      else ...[
        if (!failed && backup.size != null) sizeText(backup.size!),
        context.t(
          backup.scheduled
              ? 'mobile.backups.kind_scheduled'
              : 'mobile.backups.kind_manual',
        ),
        if (backup.repoName != null) backup.repoName!,
      ],
    ];
    final message = failed ? backup.failureMessage : null;
    return GpPressable(
      label: '$title. $statusText. ${parts.join(', ')}',
      onPressed: onPressed,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tileColor,
                shape: BoxShape.circle,
              ),
              child: running
                  ? GpSpin(child: GpIcon(icon, color: statusColor, size: 20))
                  : GpIcon(icon, color: statusColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: GpText.rowTitle.copyWith(color: c.foreground),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    parts.join(' · '),
                    style: GpText.small.copyWith(color: c.muted),
                  ),
                  if (message != null && message.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      message,
                      style: GpText.small.copyWith(color: statusColor),
                    ),
                  ],
                  if (running) ...[
                    const SizedBox(height: 10),
                    GpProgressBar(color: c.accent),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(statusText, style: GpText.chip.copyWith(color: statusColor)),
          ],
        ),
      ),
    );
  }
}

/// "Started just now", "Started 4 min ago" or "Started Today 16:00".
String _startedText(BuildContext context, DateTime? at) {
  if (at == null) return context.t('mobile.backups.started_now');
  final minutes = DateTime.now().difference(at).inMinutes;
  if (minutes < 1) return context.t('mobile.backups.started_now');
  if (minutes < 60) {
    return context.t('mobile.backups.started_minutes', {'n': minutes});
  }
  return context.t('mobile.backups.started_at', {
    'when': whenText(I18nScope.of(context), at),
  });
}
